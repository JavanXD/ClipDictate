import Foundation
import XCTest
@testable import ClipDictate

final class DiskSpaceTests: XCTestCase {
    func testLevelThresholds() {
        XCTAssertEqual(DiskSpace.level(freeBytes: DiskSpace.criticalFreeBytes - 1), .critical)
        XCTAssertEqual(DiskSpace.level(freeBytes: DiskSpace.criticalFreeBytes), .low)
        XCTAssertEqual(DiskSpace.level(freeBytes: DiskSpace.lowFreeBytes - 1), .low)
        XCTAssertEqual(DiskSpace.level(freeBytes: DiskSpace.lowFreeBytes), .ok)
        XCTAssertEqual(DiskSpace.level(freeBytes: 50_000_000_000), .ok)
    }

    func testDetectsCocoaOutOfSpace() {
        let error = NSError(
            domain: NSCocoaErrorDomain,
            code: NSFileWriteOutOfSpaceError,
            userInfo: nil
        )
        XCTAssertTrue(DiskSpace.isOutOfSpace(error))
        XCTAssertEqual(DiskSpace.mapCaptureError(error).code, AppError.insufficientDiskSpace.code)
    }

    func testDetectsPOSIXENOSPC() {
        let error = NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC), userInfo: nil)
        XCTAssertTrue(DiskSpace.isOutOfSpace(error))
    }

    func testDetectsNestedUnderlyingOutOfSpace() {
        let underlying = NSError(
            domain: NSCocoaErrorDomain,
            code: NSFileWriteOutOfSpaceError,
            userInfo: nil
        )
        let outer = NSError(
            domain: "AVFoundationErrorDomain",
            code: -11800,
            userInfo: [NSUnderlyingErrorKey: underlying]
        )
        XCTAssertTrue(DiskSpace.isOutOfSpace(outer))
    }

    func testMapPreservesMicrophoneDenied() {
        let mapped = DiskSpace.mapCaptureError(AppError.microphoneDenied(underlying: nil))
        XCTAssertEqual(mapped.code, AppError.microphoneDenied(underlying: nil).code)
    }

    func testMapUnknownKeepsGenericError() {
        let error = NSError(domain: "test", code: 42, userInfo: nil)
        let mapped = DiskSpace.mapCaptureError(error)
        XCTAssertEqual(mapped.code, AppError.unknown(underlying: error).code)
        XCTAssertFalse(DiskSpace.isOutOfSpace(error))
    }
}
