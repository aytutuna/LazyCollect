import CoreGraphics
import Foundation
import XCTest
import LazyScanFfi
@testable import CollectScan
@testable import CollectScanModel

// DocAligner's FastViT-T8 in the Rust scanner, on the SmartDoc frames in Fixtures/Pages: the page finder within 4 % of the photo's
// diagonal of the ground truth. On the iPhone and its Simulator the core links ONNX Runtime in (Core ML in
// front of the CPU); on the Mac it loads the library LAZYCOLLECT_ORT_LIBRARY names. Skipped when the model or the library is not
// there, unless LAZYCOLLECT_REQUIRE_CORNER_MODEL=1 (CI has both), where that fails.

final class ScannerModelTests: XCTestCase {
    private let finderTolerance: Double = 0.04

    private func scanner() throws -> LazyScanFfi.Scanner {
        let required = ProcessInfo.processInfo.environment["LAZYCOLLECT_REQUIRE_CORNER_MODEL"] == "1"
        guard BundledModel.isAvailable else {
            if required { XCTFail("The corner model is not in CollectScanModel's bundle") }
            throw XCTSkip("The corner model is not fetched (scripts/fetch_docaligner.sh)")
        }
        var library = ""
        #if os(macOS)
        guard let path = ProcessInfo.processInfo.environment["LAZYCOLLECT_ORT_LIBRARY"] else {
            if required { XCTFail("LAZYCOLLECT_ORT_LIBRARY is not set") }
            throw XCTSkip("LAZYCOLLECT_ORT_LIBRARY does not name the ONNX Runtime library")
        }
        library = path
        #endif
        let made = Scanners.make(library: library)
        try made.ready()
        print("ENGINE \(try made.engine())")
        return made
    }

    /// The farthest a corner of `found` lies from the truth, as a share of the diagonal, whichever corner of the truth it is
    /// paired with (the corners are named by where they sit in the photo, the truth by the page's own top left).
    private func spread(_ found: Quad, _ truth: Quad, diagonal: Double) -> Double {
        var best = Double.greatestFiniteMagnitude
        for shift in 0..<4 {
            var worst = 0.0
            for i in 0..<4 {
                worst = max(worst, Double(hypot(found[i].x - truth[i + shift].x, found[i].y - truth[i + shift].y)))
            }
            best = min(best, worst)
        }
        return best / diagonal
    }

    func testTheModelFindsEveryPageWithinFourPercentOfTheDiagonal() throws {
        let scanner = try scanner()
        var clear = 0
        for photo in try PageFixtures.all() {
            let image = try PageFixtures.read(photo)
            let found = scanner.find(image)
            let diagonal = (Double(image.width) * Double(image.width) + Double(image.height) * Double(image.height)).squareRoot()
            let moved = spread(found.corners, photo.truth, diagonal: diagonal)
            XCTAssertLessThan(moved, finderTolerance, "the page finder missed the page in \(photo.file)")
            if found.clear { clear += 1 }
        }
        XCTAssertGreaterThan(clear, 0, "no page was cut out without asking")
    }
}
