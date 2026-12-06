import XCTest
@testable import MacDynamicIslandKit

final class ProductIdentityTests: XCTestCase {
    func testCanonicalIdentityFeedsEveryProductBoundary() {
        XCTAssertEqual(ProductIdentity.displayName, "MacDynamicIsland")
        XCTAssertEqual(ProductIdentity.bundleIdentifier, "org.macdynamicisland.app")
        XCTAssertEqual(ProductIdentity.supportDirectoryName, "MacDynamicIsland")
        XCTAssertEqual(ProductIdentity.screenshotDirectoryName, "MacDynamicIsland")
        XCTAssertEqual(ProductIdentity.helperResourceName, "libmacdynamicislandmedia")
        XCTAssertEqual(ProductIdentity.internalPasteboardType, "org.macdynamicisland.app.internal")
    }
}
