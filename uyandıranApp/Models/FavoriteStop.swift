import Foundation
import CoreLocation
import Observation

/// A saved transit stop/destination for one-tap alarm setup.
nonisolated struct FavoriteStop: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String
    var subtitle: String?
    let latitude: Double
    let longitude: Double
    var radius: Double
    var iconName: String

    init(
        id: UUID = UUID(),
        name: String,
        subtitle: String? = nil,
        coordinate: CLLocationCoordinate2D,
        radius: Double,
        iconName: String = "tram.fill"
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
        self.radius = radius
        self.iconName = iconName
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    @MainActor
    func toAlarmTarget() -> AlarmTarget {
        AlarmTarget(coordinate: coordinate, title: name, subtitle: subtitle)
    }
}

/// Quick-pick SF Symbol icons for favorite stops.
enum FavoriteStopIcon: String, CaseIterable, Identifiable, Sendable {
    case home = "house.fill"
    case work = "briefcase.fill"
    case school = "graduationcap.fill"
    case transit = "tram.fill"
    case pin = "mappin.circle.fill"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .home: return "Ev"
        case .work: return "İş"
        case .school: return "Okul"
        case .transit: return "Durak"
        case .pin: return "Özel"
        }
    }
}

/// Persisted store of user favorite stops (1 free, unlimited with Pro).
@Observable
final class FavoriteStopsStore {
    static let maxFreeFavorites = 1
    private static let storageKey = "durakalarm.favoriteStops"

    var stops: [FavoriteStop] = []

    init() {
        load()
    }

    func add(_ stop: FavoriteStop) {
        stops.insert(stop, at: 0)
        save()
    }

    func remove(id: UUID) {
        stops.removeAll { $0.id == id }
        save()
    }

    func matchingStop(near coordinate: CLLocationCoordinate2D) -> FavoriteStop? {
        let targetLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        return stops.first { stop in
            let stopLoc = CLLocation(latitude: stop.latitude, longitude: stop.longitude)
            return stopLoc.distance(from: targetLocation) <= 80
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode([FavoriteStop].self, from: data) else {
            return
        }
        stops = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(stops) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }
}
