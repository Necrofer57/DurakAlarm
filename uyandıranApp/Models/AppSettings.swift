import Foundation
import SwiftUI
import Observation

/// Appearance theme preference selectable in Settings.
enum AppTheme: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "Sistem"
        case .light: return "Açık"
        case .dark: return "Koyu"
        }
    }

    var iconName: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    var description: String {
        switch self {
        case .system: return "Cihazınızın sistem görünümünü otomatik takip eder."
        case .light: return "Gündüz yolculukları için parlak açık tema."
        case .dark: return "Gece yolculuklarında gözünüzü yormayan koyu tema."
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Alarm sound options selectable in Settings.
enum AlarmSoundOption: String, CaseIterable, Identifiable, Sendable {
    case systemDefault
    case radarPulse
    case digitalClock
    case classicBell
    case urgentSiren
    case melodicChime

    var id: String { rawValue }

    var title: String {
        switch self {
        case .systemDefault: return "iPhone Sistem Alarmı"
        case .radarPulse: return "Güçlü Radar"
        case .digitalClock: return "Dijital Saat"
        case .classicBell: return "Klasik Çalar Saat"
        case .urgentSiren: return "Acil Uyandırma"
        case .melodicChime: return "Parlak Melodi"
        }
    }

    var subtitle: String {
        switch self {
        case .systemDefault: return "Yerleşik sistem alarmı ve yüksek sesli uyarı"
        case .radarPulse: return "Yüksek sesli ritmik uyandırma tonu"
        case .digitalClock: return "Keskin dijital çalar saat bip sesi"
        case .classicBell: return "Hızlı mekanik çift zil sesi"
        case .urgentSiren: return "Yükselen-alçalan güçlü siren"
        case .melodicChime: return "Net ve kademeli uyandırma melodisi"
        }
    }

    var iconName: String {
        switch self {
        case .systemDefault: return "iphone.radiowaves.left.and.right"
        case .radarPulse: return "dot.radiowaves.left.and.right"
        case .digitalClock: return "deskclock.fill"
        case .classicBell: return "bell.and.waves.left.and.right.fill"
        case .urgentSiren: return "exclamationmark.triangle.fill"
        case .melodicChime: return "music.note"
        }
    }

    var notificationFileName: String {
        "alarm_\(rawValue).wav"
    }
}

/// Persisted user preferences for appearance theme and alarm sound.
@Observable
final class AppSettings {
    private static let themeKey = "durakalarm.theme"
    private static let soundKey = "durakalarm.alarmSound"
    private static let preAlertEnabledKey = "durakalarm.preAlertEnabled"
    private static let preAlertExtraDistanceKey = "durakalarm.preAlertExtraDistance"
    private static let onboardingKey = "durakalarm.hasCompletedOnboarding"

    static let preAlertExtraDistancePresets: [Double] = [500, 1000, 1500, 2000]

    var theme: AppTheme {
        didSet {
            UserDefaults.standard.set(theme.rawValue, forKey: Self.themeKey)
        }
    }

    var selectedSound: AlarmSoundOption {
        didSet {
            UserDefaults.standard.set(selectedSound.rawValue, forKey: Self.soundKey)
        }
    }

    var preAlertEnabled: Bool {
        didSet {
            UserDefaults.standard.set(preAlertEnabled, forKey: Self.preAlertEnabledKey)
        }
    }

    var preAlertExtraDistance: Double {
        didSet {
            UserDefaults.standard.set(preAlertExtraDistance, forKey: Self.preAlertExtraDistanceKey)
        }
    }

    var hasCompletedOnboarding: Bool {
        didSet {
            UserDefaults.standard.set(hasCompletedOnboarding, forKey: Self.onboardingKey)
        }
    }

    init() {
        let defaults = UserDefaults.standard
        let savedTheme = defaults.string(forKey: Self.themeKey)
            .flatMap(AppTheme.init(rawValue:)) ?? .system
        let savedSound = defaults.string(forKey: Self.soundKey)
            .flatMap(AlarmSoundOption.init(rawValue:)) ?? .systemDefault
        let savedExtraDistance = defaults.object(forKey: Self.preAlertExtraDistanceKey) as? Double ?? 1000

        self.theme = savedTheme
        self.selectedSound = savedSound
        self.preAlertEnabled = defaults.bool(forKey: Self.preAlertEnabledKey)
        self.preAlertExtraDistance = savedExtraDistance
        self.hasCompletedOnboarding = defaults.bool(forKey: Self.onboardingKey)
    }
}
