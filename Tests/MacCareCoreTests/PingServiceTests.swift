import MacCareCore
import XCTest

final class PingServiceTests: XCTestCase {
    func testHostValidationAcceptsAddressesAndRejectsShellText() {
        XCTAssertTrue(PingHost.isValid("8.8.8.8"))
        XCTAssertTrue(PingHost.isValid("192.168.1.1"))
        XCTAssertTrue(PingHost.isValid("example.com"))
        XCTAssertFalse(PingHost.isValid("8.8.8.8; rm -rf /"))
        XCTAssertFalse(PingHost.isValid(""))
        XCTAssertFalse(PingHost.isValid("-n"))
        XCTAssertFalse(PingHost.isValid("-c"))
    }

    func testParsesPingLatency() {
        let output = "64 bytes from 8.8.8.8: icmp_seq=0 ttl=115 time=18.432 ms"
        XCTAssertEqual(PingService.parseMilliseconds(output), 18.432)
    }

    func testLocalhostPingReplies() {
        let result = PingService.ping("127.0.0.1")
        XCTAssertTrue(result.reachable)
        XCTAssertNotNil(result.milliseconds)
    }
}
