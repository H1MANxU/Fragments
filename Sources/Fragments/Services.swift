import SwiftUI
import DeskCore
import EventKit

final class Metrics: ObservableObject {
    @Published var cpu = [Double]()
    @Published var ram = [Double]()
    @Published var battery: Int?
    private var last: FDSample?
    func sample() {
        let next = fd_sample()
        defer { last = next }
        battery = next.battery >= 0 ? Int(next.battery) : nil
        ram = Array((ram + [min(100,next.memory)]).suffix(36))
        guard let prev = last, next.active >= prev.active, next.idle >= prev.idle else { return }
        let used = Double(next.active - prev.active)
        let total = used + Double(next.idle - prev.idle)
        if total > 0 { cpu = Array((cpu + [100*used/total]).suffix(36)) }
    }
}

final class Forecast: ObservableObject {
    struct Locations: Decodable {
        struct Place: Decodable { let name: String; let latitude, longitude: Double }
        let results: [Place]?
    }
    struct Response: Decodable {
        struct Now: Decodable { let temperature_2m: Double; let weather_code, is_day: Int }
        let current: Now
    }
    @Published var place = ""
    @Published var icon = "cloud.sun.fill"
    @Published var temp = ""
    @Published var message = "Set a city in Studio"
    private var query = ""
    private var nextUpdate = Date.distantPast
    private var request: Task<Void,Never>?
    func refresh(_ value: String?, force: Bool = false) {
        let city = (value ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
        guard force || city != query || Date() >= nextUpdate else { return }
        request?.cancel()
        query = city
        nextUpdate = Date().addingTimeInterval(1800)
        if city.isEmpty { place = ""; temp = ""; message = "Set a city in Studio"; return }
        if force { temp = "" }
        message = "Checking weather…"
        request = Task { @MainActor in
            do {
                var parts = URLComponents(string:"https://geocoding-api.open-meteo.com/v1/search")!
                parts.queryItems = [URLQueryItem(name:"name",value:city),URLQueryItem(name:"count",value:"1")]
                guard let url = parts.url else { throw URLError(.badURL) }
                let (data,_) = try await URLSession.shared.data(from:url)
                let result = try JSONDecoder().decode(Locations.self,from:data)
                try Task.checkCancellation()
                guard let location = result.results?.first else { temp = ""; message = "City not found"; return }
                let address = "https://api.open-meteo.com/v1/forecast?latitude=\(location.latitude)&longitude=\(location.longitude)&current=temperature_2m,weather_code,is_day"
                guard let target = URL(string:address) else { throw URLError(.badURL) }
                let (forecast,_) = try await URLSession.shared.data(from:target)
                let current = try JSONDecoder().decode(Response.self,from:forecast).current
                try Task.checkCancellation()
                place = location.name
                temp = "\(Int(current.temperature_2m.rounded()))°C"
                switch current.weather_code {
                case 0: icon = current.is_day == 1 ? "sun.max.fill" : "moon.stars.fill"
                case 1...3: icon = current.is_day == 1 ? "cloud.sun.fill" : "cloud.moon.fill"
                case 45,48: icon = "cloud.fog.fill"
                case 71...77,85,86: icon = "cloud.snow.fill"
                case 95...99: icon = "cloud.bolt.rain.fill"
                default: icon = "cloud.rain.fill"
                }
                message = ""
            } catch {
                guard !Task.isCancelled else { return }
                temp = ""
                message = "Weather unavailable"
                nextUpdate = Date().addingTimeInterval(300)
            }
        }
    }
}

final class Agenda: ObservableObject {
    private let source = EKEventStore()
    @Published var next = ""
    func enable(_ done: @escaping (Bool) -> Void) {
        source.requestFullAccessToEvents { granted,_ in
            DispatchQueue.main.async { done(granted); self.reload(granted) }
        }
    }
    func reload(_ enabled: Bool) {
        guard enabled, EKEventStore.authorizationStatus(for:.event) == .fullAccess else { next = ""; return }
        let now = Date()
        let pred = source.predicateForEvents(withStart:now,end:now.addingTimeInterval(86400),calendars:nil)
        let event = source.events(matching:pred).filter { !$0.isAllDay && $0.startDate >= now }
            .min { $0.startDate < $1.startDate }
        next = event.map { $0.startDate.formatted(date:.omitted,time:.shortened) + "  " + ($0.title ?? "Event") } ?? "No events in the next 24h"
    }
}

// Run once per clock minute. Manual switches survive until the next boundary.
final class Automation {
    private var last: Date?
    func tick(_ store: Store, now: Date = Date()) {
        let rules = (store.board.rules ?? []).filter { $0.appID == nil }
        defer { last = now }
        guard let previous = last else { return }
        guard let winner = rules.min(by:{ $0.age(at:now) < $1.age(at:now) }) else { return }
        let priorMinute = Int(previous.timeIntervalSince1970 / 60)
        let elapsedMinutes = Int(now.timeIntervalSince1970 / 60) - priorMinute
        if elapsedMinutes > winner.age(at:now) {
            store.activate(winner.scene)
        }
    }
    func activated(_ id: String, _ store: Store) {
        if let target = store.board.rules?.last(where:{ $0.appID == id }) { store.activate(target.scene) }
    }
}
