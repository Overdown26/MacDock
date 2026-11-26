import XCTest
@testable import MacDock

final class DriveListTests: XCTestCase {
    private func external(_ path: String, internal isInternal: Bool?, ejectable: Bool = false,
                          removable: Bool = false, local: Bool = true) -> Bool {
        DriveList.isExternal(path: path, isInternal: isInternal, isEjectable: ejectable,
                             isRemovable: removable, isLocal: local)
    }

    func testOnlyDisconnectableLocalVolumesAreListed() {
        XCTAssertFalse(external("/", internal: true))
        XCTAssertFalse(external("/System/Volumes/Data", internal: false, ejectable: true))
        XCTAssertFalse(external("/Volumes/SecondInternal", internal: true))
        XCTAssertFalse(external("/Volumes/Share", internal: false, local: false))
        XCTAssertTrue(external("/Volumes/USB", internal: false))
        XCTAssertTrue(external("/Volumes/Card", internal: true, removable: true))
        XCTAssertTrue(external("/Volumes/Image", internal: nil, ejectable: true))
    }
}
