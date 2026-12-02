import SwiftUI

@main
struct DurakAlarmApp: App {
    @State private var settings: AppSettings
    @State private var subscriptionManager: SubscriptionManager
    @State private var favoritesStore: FavoriteStopsStore
    @State private var alarmManager: LocationAlarmManager

    init() {
        let appSettings = AppSettings()
        let subManager = SubscriptionManager()
        let favStore = FavoriteStopsStore()
        _settings = State(initialValue: appSettings)
        _subscriptionManager = State(initialValue: subManager)
        _favoritesStore = State(initialValue: favStore)
        _alarmManager = State(
            initialValue: LocationAlarmManager(
                settings: appSettings,
                subscriptionManager: subManager
            )
        )
    }

    var body: some Scene {
        WindowGroup {
            ContentView(
                alarmManager: alarmManager,
                settings: settings,
                subscriptionManager: subscriptionManager,
                favoritesStore: favoritesStore
            )
            .preferredColorScheme(settings.theme.colorScheme)
            .task {
                subscriptionManager.start()
            }
        }
    }
}
