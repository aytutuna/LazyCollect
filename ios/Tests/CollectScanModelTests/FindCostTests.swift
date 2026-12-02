import Foundation
import LazyScanFfi
import XCTest
@testable import CollectScan
@testable import CollectScanModel

// What finding the page in one shot costs: the corner model, the page's edges and the checks, in one call of the core. Prints
// FINDCOST lines.
final class FindCostTests: XCTestCase {
    func testAShotFindCost() throws {
        guard BundledModel.isAvailable else { throw XCTSkip("no model") }
        var library = ""
        #if os(macOS)
        library = ProcessInfo.processInfo.environment["LAZYCOLLECT_ORT_LIBRARY"] ?? ""
        #endif
        let scanner = Scanners.make(library: library)
        try scanner.ready()
        var images: [RgbaImage] = []
        for photo in try PageFixtures.all() { images.append(try PageFixtures.read(photo)) }
        _ = scanner.find(images[0])
        for pass in 1...3 {
            let started = DispatchTime.now().uptimeNanoseconds
            for image in images { _ = scanner.find(image) }
            let each = Double(DispatchTime.now().uptimeNanoseconds - started) / Double(images.count) / 1e6
            print(String(format: "FINDCOST pass %d: %.1f ms a photo (%dx%d)", pass, each, images[0].width, images[0].height))
        }
    }
}
