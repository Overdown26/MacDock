import SwiftUI
import AppKit

/// A place whose temperature can be shown
struct City: Codable, Equatable, Identifiable {
    let name: String
    /// State and country, to tell namesakes apart
    let region: String
    let latitude: Double
    let longitude: Double

    var id: String { "\(latitude),\(longitude)" }

    static let mexicoCity = City(name: "Ciudad de México", region: "CDMX, Mexico",
                                 latitude: 19.4326, longitude: -99.1332)
}

struct Temperature: Equatable {
    let current: Double
    let high: Double
    let low: Double
}

/// Talks to Open-Meteo, a free service without account. It receives the chosen city's
/// coordinates (or the text typed to search for one) and, like any server, the IP address.
/// Nothing about this Mac or its location is sent, and no cookies or cache are kept.
enum OpenMeteo {
    static func forecastURL(for city: City) -> URL {
        var parts = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        parts.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", city.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", city.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "1")
        ]
        return parts.url!
    }

    static func searchURL(for text: String) -> URL {
        var parts = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        parts.queryItems = [URLQueryItem(name: "name", value: text), URLQueryItem(name: "count", value: "8"),
                            URLQueryItem(name: "language", value: "es")]
        return parts.url!
    }

    static func temperature(from data: Data) -> Temperature? {
        struct Reply: Decodable {
            struct Current: Decodable { let temperature_2m: Double }
            struct Daily: Decodable { let temperature_2m_max: [Double]; let temperature_2m_min: [Double] }
            let current: Current
            let daily: Daily
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data),
              let high = reply.daily.temperature_2m_max.first, let low = reply.daily.temperature_2m_min.first
        else { return nil }
        return Temperature(current: reply.current.temperature_2m, high: high, low: low)
    }

    /// Nil when the reply cannot be read; empty when nothing matches
    static func cities(from data: Data) -> [City]? {
        struct Reply: Decodable {
            struct Place: Decodable {
                let name: String; let latitude: Double; let longitude: Double
                let admin1: String?; let country: String?
            }
            let results: [Place]?
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { return nil }
        return (reply.results ?? []).map {
            City(name: $0.name, region: [$0.admin1, $0.country].compactMap { $0 }.joined(separator: ", "),
                 latitude: $0.latitude, longitude: $0.longitude)
        }
    }

    static let session = URLSession(configuration: .ephemeral)
}

/// The temperature of the chosen city, refreshed every quarter of an hour
final class Weather: ObservableObject {
    static let shared = Weather()
    private static let key = "weatherCity"
    private static let interval: TimeInterval = 15 * 60

    @Published private(set) var city: City
    @Published private(set) var temperature: Temperature?

    private var timer: Timer?
    private var updated = Date.distantPast

    private init() {
        city = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(City.self, from: $0) } ?? .mexicoCity
        // Checks often, fetches only when the value is old: that also covers waking from sleep
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.refreshIfOld()
        }
        timer?.tolerance = 10
        refresh()
    }

    func choose(_ newCity: City) {
        city = newCity
        temperature = nil
        UserDefaults.standard.set(try? JSONEncoder().encode(newCity), forKey: Self.key)
        refresh()
    }

    private func refreshIfOld() {
        if Date().timeIntervalSince(updated) >= Self.interval { refresh() }
    }

    func refresh() {
        let asked = city
        OpenMeteo.session.dataTask(with: OpenMeteo.forecastURL(for: asked)) { [weak self] data, _, _ in
            let result = data.flatMap(OpenMeteo.temperature(from:))
            DispatchQueue.main.async {
                guard let self = self, self.city == asked else { return }
                if let result = result {
                    self.temperature = result
                    self.updated = Date()
                } else if Date().timeIntervalSince(self.updated) > 4 * Self.interval {
                    self.temperature = nil // too old to show as today's
                }
            }
        }.resume()
    }
}

/// Search results while choosing a city
final class CitySearch: ObservableObject {
    @Published private(set) var results: [City] = []
    @Published private(set) var message: String?
    var onChange: (() -> Void)?
    private var pending: DispatchWorkItem?
    private var task: URLSessionDataTask?

    /// Waits for a pause in the typing before asking
    func search(_ text: String) {
        pending?.cancel()
        task?.cancel()
        let query = text.trimmingCharacters(in: .whitespaces)
        guard query.count >= 3 else {
            results = []
            message = nil
            onChange?()
            return
        }
        let work = DispatchWorkItem { [weak self] in self?.ask(query) }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    private func ask(_ query: String) {
        task = OpenMeteo.session.dataTask(with: OpenMeteo.searchURL(for: query)) { [weak self] data, _, error in
            if (error as? URLError)?.code == .cancelled { return }
            let found = data.flatMap(OpenMeteo.cities(from:))
            DispatchQueue.main.async {
                self?.results = found ?? []
                self?.message = found == nil ? "Could not search. Check the connection."
                    : (found!.isEmpty ? "No city found" : nil)
                self?.onChange?()
            }
        }
        task?.resume()
    }
}

struct CityPickerView: View {
    static let width: CGFloat = 300

    @ObservedObject var search: CitySearch
    @ObservedObject private var weather = Weather.shared
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(weather.city.name).font(Win11.font(14)).fontWeight(.semibold).lineLimit(1)
            Text(summary).font(Win11.font(12)).foregroundColor(Win11.secondaryText)

            TextField("Search city…", text: $text)
                .textFieldStyle(.plain)
                .font(Win11.font(13))
                .focused($focused)
                .padding(.horizontal, 10).frame(height: 32)
                .background(RoundedRectangle(cornerRadius: Win11.corner).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: Win11.corner).stroke(Win11.stroke, lineWidth: 1))
                .onChange(of: text) { search.search($0) }
                .onSubmit { if let first = search.results.first { choose(first) } }

            ForEach(search.results) { city in
                Button { choose(city) } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(city.name).font(Win11.font(13))
                        Text(city.region).font(Win11.font(11)).foregroundColor(Win11.secondaryText)
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if let message = search.message {
                Text(message).font(Win11.font(12)).foregroundColor(Win11.secondaryText)
            }
            Text("Data: Open-Meteo.com").font(Win11.font(10)).foregroundColor(Win11.secondaryText)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .win11Card(width: Self.width)
        .onExitCommand { WeatherController.shared.close() }
        .onAppear { DispatchQueue.main.async { focused = true } }
    }

    private var summary: String {
        guard let t = weather.temperature else { return "Temperature not available" }
        return "Now \(Int(t.current.rounded()))°C · High \(Int(t.high.rounded()))° · Low \(Int(t.low.rounded()))°"
    }

    private func choose(_ city: City) {
        weather.choose(city)
        WeatherController.shared.close()
    }
}

final class WeatherController {
    static let shared = WeatherController()

    private let flyout = Flyout()

    private init() {}

    func toggle(on screen: NSScreen) {
        guard flyout.shouldOpen() else { return }
        CalendarController.shared.close()
        EjectController.shared.close()
        let search = CitySearch()
        flyout.open(CityPickerView(search: search), on: screen)
        // The panel grows with the results
        search.onChange = { [weak self] in
            DispatchQueue.main.async { self?.flyout.resize(on: screen) }
        }
        Weather.shared.refresh()
    }

    func close() {
        flyout.close()
    }
}

struct TemperatureButton: View {
    let screen: NSScreen
    @ObservedObject private var weather = Weather.shared

    var body: some View {
        Button {
            Tooltip.shared.hide()
            WeatherController.shared.toggle(on: screen)
        } label: {
            Text(weather.temperature.map { "\(Int($0.current.rounded()))°C" } ?? "--°")
                .font(Win11.font(13))
                .foregroundColor(Win11.text)
                .fixedSize()
                .modifier(Win11Button(width: 46))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Temperature in \(weather.city.name)")
        // Resting the pointer on it names the city
        .onHover { hovering in
            if hovering {
                Tooltip.shared.show(weather.city.name)
            } else {
                Tooltip.shared.hide()
            }
        }
    }
}
