import XCTest
@testable import MacDock

final class WeatherTests: XCTestCase {
    func testRequestCarriesOnlyTheCityCoordinates() {
        let items = URLComponents(url: OpenMeteo.forecastURL(for: .mexicoCity), resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertEqual(items.first { $0.name == "latitude" }?.value, "19.4326")
        XCTAssertEqual(items.first { $0.name == "longitude" }?.value, "-99.1332")
        XCTAssertEqual(Set(items.map(\.name)), ["latitude", "longitude", "current", "daily", "timezone", "forecast_days"])
    }

    func testReadsTemperature() {
        let reply = #"{"current":{"temperature_2m":21.4},"daily":{"temperature_2m_max":[25.1],"temperature_2m_min":[11.9]}}"#
        XCTAssertEqual(OpenMeteo.temperature(from: Data(reply.utf8)), Temperature(current: 21.4, high: 25.1, low: 11.9))
        XCTAssertNil(OpenMeteo.temperature(from: Data(#"{"error":true}"#.utf8)))
    }

    func testReadsCitiesAndNoResults() {
        let reply = #"{"results":[{"name":"Puebla","latitude":19.04,"longitude":-98.2,"admin1":"Puebla","country":"México"}]}"#
        XCTAssertEqual(OpenMeteo.cities(from: Data(reply.utf8))?.first?.region, "Puebla, México")
        XCTAssertEqual(OpenMeteo.cities(from: Data(#"{"generationtime_ms":1}"#.utf8)), [])
        XCTAssertNil(OpenMeteo.cities(from: Data("<html>".utf8)))
    }
}
