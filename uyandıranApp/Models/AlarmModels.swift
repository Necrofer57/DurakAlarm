import Foundation
import CoreLocation

/// Represents the user-selected transit destination to monitor.
nonisolated struct AlarmTarget: Equatable, Codable, Sendable {
    let latitude: Double
    let longitude: Double
    var title: String
    var subtitle: String?

    init(
        coordinate: CLLocationCoordinate2D,
        title: String = "Seçilen Konum",
        subtitle: String? = nil
    ) {
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
        self.title = title
        self.subtitle = subtitle
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var location: CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }
}

/// Persisted snapshot of an armed alarm so active trips survive app termination and background relaunches.
nonisolated struct PersistedArmedAlarm: Codable, Equatable, Sendable {
    let target: AlarmTarget
    let radius: Double
    let armedStartDate: Date
    var hasTriggeredPreAlert: Bool
    let preAlertRadius: Double?
}

/// Lifecycle state of the location alarm.
enum AlarmState: Equatable, Sendable {
    case idle
    case configuring
    case armed
    case ringing
}

/// Constants for geofence radius bounds and quick-select presets.
enum AlarmRadius {
    static let min: Double = 100
    static let max: Double = 5000
    static let step: Double = 50
    static let defaultValue: Double = 500
    static let presets: [Double] = [250, 500, 1000, 2000]
}

/// Formats meter distances for Turkish UI presentation.
enum DistanceFormatter {
    private static let kmFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        return formatter
    }()

    static func format(_ meters: Double) -> String {
        let clamped = max(0, meters)
        if clamped < 1000 {
            return "\(Int(clamped.rounded())) m"
        }
        let kilometers = clamped / 1000.0
        let formatted = kmFormatter.string(from: NSNumber(value: kilometers)) ?? String(format: "%.1f", kilometers)
        return "\(formatted) km"
    }
}
