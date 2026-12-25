import MacCareCore
import XCTest

final class SystemMetricsTests: XCTestCase {
    func testSamplerReturnsLiveHardwareSnapshot() {
        let sampler = SystemMetricsSampler()
        _ = sampler.sample()
        Thread.sleep(forTimeInterval: 0.2)
        let snapshot = sampler.sample()
        XCTAssertGreaterThan(snapshot.memoryTotal, 0)
        XCTAssertGreaterThanOrEqual(snapshot.cpuUsage, 0)
        XCTAssertLessThanOrEqual(snapshot.cpuUsage, 1)
        XCTAssertGreaterThan(snapshot.diskTotal, 0)
        XCTAssertGreaterThan(snapshot.processCount, 0)
        XCTAssertFalse(snapshot.thermalState.isEmpty)
        if let temperature = snapshot.cpuTemperature {
            XCTAssertGreaterThanOrEqual(temperature, 20)
            XCTAssertLessThanOrEqual(temperature, 110)
        }
    }
}
