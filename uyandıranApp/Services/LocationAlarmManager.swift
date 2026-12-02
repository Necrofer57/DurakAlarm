import Foundation
import CoreLocation
import MapKit
import UserNotifications
import Observation

/// Manages destination selection, geofence monitoring, background location updates, and alarm triggering.
@Observable
final class LocationAlarmManager {
    nonisolated fileprivate static let regionIdentifier = "com.durakalarm.activeRegion"
    nonisolated fileprivate static let preAlertRegionIdentifier = "com.durakalarm.preAlertRegion"
    nonisolated fileprivate static let notificationIdentifier = "com.durakalarm.wakeNotification"
    nonisolated fileprivate static let regionNotificationIdentifier = "com.durakalarm.regionNotification"
    nonisolated fileprivate static let preAlertNotificationIdentifier = "com.durakalarm.preAlertNotification"
    private static let persistedArmedAlarmKey = "durakalarm.persistedArmedAlarm"
    private static let fairCancelQuotaThresholdSeconds: TimeInterval = 300

    private static var isRunningInPreviews: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    var state: AlarmState = .idle
    var target: AlarmTarget?
    var radius: Double = AlarmRadius.defaultValue
    var userLocation: CLLocation?
    var authorizationStatus: CLAuthorizationStatus = .notDetermined
    var previewingSound: AlarmSoundOption?
    var deviceVolume: Float = 1.0
    var permissionAlertMessage: String?
    var hasTriggeredPreAlert: Bool = false
    var preAlertBannerMessage: String?

    var isTestingAlarm: Bool {
        previewingSound != nil
    }

    let settings: AppSettings
    let subscriptionManager: SubscriptionManager

    @ObservationIgnored private lazy var locationManager = CLLocationManager()
    @ObservationIgnored private let delegateProxy = DelegateProxy()
    @ObservationIgnored private let geocoder = CLGeocoder()
    @ObservationIgnored private var geocodeTask: Task<Void, Never>?
    @ObservationIgnored private var pendingArmAfterAuth = false
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var hasRequestedInitialAuth = false
    @ObservationIgnored private var testPreviewTask: Task<Void, Never>?
    @ObservationIgnored private var armedStartDate: Date?
    @ObservationIgnored private var didConsumeQuotaForCurrentTrip = false
    @ObservationIgnored private var armToken: UInt64 = 0
    @ObservationIgnored private var restoredPreAlertRadius: Double?

    var distanceToCenter: Double? {
        guard let userLocation, let target else { return nil }
        return userLocation.distance(from: target.location)
    }

    var distanceToCircleEdge: Double? {
        guard let distanceToCenter else { return nil }
        return max(0, distanceToCenter - radius)
    }

    var isUserAlreadyInsideCircle: Bool {
        guard let distanceToCenter else { return false }
        return distanceToCenter <= radius
    }

    var needsAlwaysPermissionUpgrade: Bool {
        authorizationStatus == .authorizedWhenInUse
    }

    var isLocationDenied: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    var isDeviceVolumeLow: Bool {
        deviceVolume < 0.45
    }

    var activePreAlertRadius: Double? {
        guard subscriptionManager.hasProAccess, settings.preAlertEnabled else { return nil }
        return radius + settings.preAlertExtraDistance
    }

    private var effectivePreAlertRadius: Double? {
        activePreAlertRadius ?? restoredPreAlertRadius
    }

    init(
        settings: AppSettings = AppSettings(),
        subscriptionManager: SubscriptionManager = SubscriptionManager()
    ) {
        self.settings = settings
        self.subscriptionManager = subscriptionManager
        if !Self.isRunningInPreviews {
            restorePersistedArmedAlarm()
        }
    }

    /// Lazily wires location and notification delegates after the first UI frame renders.
    func startIfNeeded() {
        guard !hasStarted, !Self.isRunningInPreviews else { return }
        hasStarted = true

        delegateProxy.onLocations = { [weak self] locations in
            guard let latest = locations.last else { return }
            self?.handleLocationUpdate(latest)
        }
        delegateProxy.onAuthorizationChange = { [weak self] status in
            self?.handleAuthorizationChange(status)
        }
        delegateProxy.onEnterRegion = { [weak self] regionIdentifier in
            guard let self else { return }
            if regionIdentifier == Self.regionIdentifier {
                self.handleRegionEntry()
            } else if regionIdentifier == Self.preAlertRegionIdentifier {
                self.handlePreAlertRegionEntry()
            }
        }
        delegateProxy.onNotificationTap = { [weak self] identifier in
            guard let self else { return }
            if (identifier == Self.notificationIdentifier || identifier == Self.regionNotificationIdentifier),
               self.state == .armed {
                self.triggerAlarm()
            }
        }

        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 5
        locationManager.delegate = delegateProxy

        UNUserNotificationCenter.current().delegate = delegateProxy
        if #available(iOS 26.0, *) {
            SystemAlarmService.shared.onActiveAlarmEnded = { [weak self] in
                guard let self else { return }
                if self.state == .ringing {
                    self.stopRinging()
                } else if self.previewingSound != nil {
                    self.testPreviewTask?.cancel()
                    self.testPreviewTask = nil
                    self.previewingSound = nil
                }
            }
        }
        refreshDeviceVolume()
        AlarmAudioManager.shared.startObservingOutputVolume { [weak self] volume in
            self?.deviceVolume = volume
        }

        if state == .armed, let target {
            enableBackgroundLocationMonitoring()
            registerGeofenceAndLocationNotification(for: target, radius: radius)
        }
    }

    /// Reads the current system media output volume off the main thread.
    func refreshDeviceVolume() {
        guard !Self.isRunningInPreviews else { return }
        AlarmAudioManager.readOutputVolume { [weak self] volume in
            Task { @MainActor [weak self] in
                self?.deviceVolume = volume
            }
        }
    }

    /// Requests foreground location permission when needed, or prompts the user to enable it in Settings.
    func requestLocationPermission() {
        guard !Self.isRunningInPreviews else { return }
        if !hasStarted {
            startIfNeeded()
            return
        }

        switch authorizationStatus {
        case .notDetermined:
            hasRequestedInitialAuth = true
            locationManager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            permissionAlertMessage = "Konum izni reddedildi. Alarmın konumunuzu takip edebilmesi için Ayarlar'dan konum iznini açın."
        case .authorizedWhenInUse, .authorizedAlways:
            beginUpdatingLocation()
        @unknown default:
            break
        }
    }

    /// Selects a destination coordinate on the map and optionally resolves a street/place title.
    func selectLocation(_ coordinate: CLLocationCoordinate2D, title: String? = nil, subtitle: String? = nil) {
        guard state != .armed && state != .ringing else { return }

        geocodeTask?.cancel()
        let fallbackCoord = String(format: "%.4f, %.4f", coordinate.latitude, coordinate.longitude)
        let resolvedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let initialTitle = (resolvedTitle?.isEmpty == false) ? resolvedTitle! : "Seçilen Konum"

        target = AlarmTarget(
            coordinate: coordinate,
            title: initialTitle,
            subtitle: subtitle ?? (resolvedTitle == nil ? fallbackCoord : nil)
        )
        state = .configuring
        refreshDeviceVolume()

        if resolvedTitle == nil || resolvedTitle?.isEmpty == true {
            reverseGeocode(coordinate: coordinate)
        }
    }

    /// Selects a saved favorite stop and restores its preferred radius.
    func selectFavorite(_ stop: FavoriteStop) {
        guard state != .armed && state != .ringing else { return }
        geocodeTask?.cancel()
        target = stop.toAlarmTarget()
        updateRadius(stop.radius)
        state = .configuring
        refreshDeviceVolume()
    }

    /// Clears the active destination and resets the state to idle.
    func clearSelection() {
        armToken &+= 1
        geocodeTask?.cancel()
        stopMonitoringInfrastructure()
        stopAllAlarmOutputs()
        previewingSound = nil
        hasTriggeredPreAlert = false
        preAlertBannerMessage = nil
        armedStartDate = nil
        restoredPreAlertRadius = nil
        didConsumeQuotaForCurrentTrip = false
        target = nil
        state = .idle
        clearPersistedArmedAlarm()
    }

    /// Updates the geofence radius clamped within allowed bounds.
    func updateRadius(_ newRadius: Double) {
        radius = min(AlarmRadius.max, max(AlarmRadius.min, newRadius))
    }

    /// Arms the wake-up alarm and begins continuous + geofence monitoring.
    func armAlarm() {
        guard !Self.isRunningInPreviews, let target else { return }
        guard subscriptionManager.canArmNewAlarm else { return }
        startIfNeeded()

        switch authorizationStatus {
        case .notDetermined:
            pendingArmAfterAuth = true
            hasRequestedInitialAuth = true
            locationManager.requestWhenInUseAuthorization()
            return
        case .denied, .restricted:
            permissionAlertMessage = "Konum izni olmadan alarm kurulamıyor. Lütfen Ayarlar'dan konum erişimine izin verin."
            return
        case .authorizedWhenInUse:
            // Ask to upgrade to Always so locked-screen / background wakeup is most reliable.
            locationManager.requestAlwaysAuthorization()
        case .authorizedAlways:
            break
        @unknown default:
            break
        }

        pendingArmAfterAuth = false
        hasTriggeredPreAlert = false
        preAlertBannerMessage = nil
        restoredPreAlertRadius = nil
        armedStartDate = Date()
        didConsumeQuotaForCurrentTrip = false
        refreshDeviceVolume()

        armToken &+= 1
        let token = armToken

        state = .armed
        persistArmedAlarm()
        enableBackgroundLocationMonitoring()

        let selectedSound = settings.selectedSound
        let currentRadius = radius
        Task { [weak self] in
            guard let self else { return }
            await AlarmAudioManager.shared.prepareNotificationSoundFile(for: selectedSound)
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            if #available(iOS 26.0, *), selectedSound == .systemDefault {
                _ = await SystemAlarmService.shared.requestAuthorizationIfNeeded()
            }

            guard self.armToken == token, self.state == .armed else { return }
            self.registerGeofenceAndLocationNotification(for: target, radius: currentRadius)

            if let userLocation = self.userLocation, userLocation.distance(from: target.location) <= currentRadius {
                self.triggerAlarm()
            }
        }
    }

    /// Cancels an armed alarm and returns to configuring the selected destination.
    func cancelAlarm() {
        armToken &+= 1
        if state == .armed,
           let armedStartDate,
           Date().timeIntervalSince(armedStartDate) >= Self.fairCancelQuotaThresholdSeconds {
            consumeFreeQuotaOnce()
        }
        pendingArmAfterAuth = false
        hasTriggeredPreAlert = false
        preAlertBannerMessage = nil
        armedStartDate = nil
        restoredPreAlertRadius = nil
        stopMonitoringInfrastructure()
        stopAllAlarmOutputs()
        clearPersistedArmedAlarm()
        state = (target != nil) ? .configuring : .idle
    }

    /// Stops a currently ringing alarm and resets the map for the next trip.
    func stopRinging() {
        armToken &+= 1
        hasTriggeredPreAlert = false
        preAlertBannerMessage = nil
        armedStartDate = nil
        restoredPreAlertRadius = nil
        didConsumeQuotaForCurrentTrip = false
        stopMonitoringInfrastructure()
        stopAllAlarmOutputs()
        clearPersistedArmedAlarm()
        target = nil
        state = .idle
    }

    /// Plays or stops a short alarm test for the currently selected sound.
    func toggleTestAlarm() {
        if previewingSound != nil {
            stopSoundPreview()
        } else {
            previewSound(settings.selectedSound)
        }
    }

    /// Previews a specific alarm sound option (or stops it if already previewing).
    func previewSound(_ sound: AlarmSoundOption) {
        guard state != .ringing else { return }
        if previewingSound == sound {
            stopSoundPreview()
            return
        }

        stopAllAlarmOutputs()
        previewingSound = sound

        testPreviewTask = Task { [weak self] in
            guard let self else { return }
            if sound == .systemDefault, #available(iOS 26.0, *) {
                let triggeredSystem = await SystemAlarmService.shared.triggerImmediateAlarm(title: "Test Alarmı")
                if triggeredSystem {
                    try? await Task.sleep(for: .milliseconds(4500))
                    guard !Task.isCancelled, self.previewingSound == sound else { return }
                    SystemAlarmService.shared.stopActiveAlarm()
                    self.previewingSound = nil
                    return
                }
            }

            guard !Task.isCancelled, self.previewingSound == sound else { return }
            AlarmAudioManager.shared.playShortPreview(sound: sound) { [weak self] in
                if self?.previewingSound == sound {
                    self?.previewingSound = nil
                }
            }
        }
    }

    /// Stops any active sound preview immediately.
    func stopSoundPreview() {
        guard previewingSound != nil else { return }
        stopAllAlarmOutputs()
        previewingSound = nil
    }

    private func stopAllAlarmOutputs() {
        testPreviewTask?.cancel()
        testPreviewTask = nil
        if #available(iOS 26.0, *) {
            SystemAlarmService.shared.stopActiveAlarm()
        }
        AlarmAudioManager.shared.stopAlarm()
    }

    // MARK: - Private Helpers

    private func handleLocationUpdate(_ location: CLLocation) {
        userLocation = location
        guard state == .armed, let target else { return }

        let distance = location.distance(from: target.location)
        if distance <= radius {
            triggerAlarm()
        } else if !hasTriggeredPreAlert,
                  let outerRadius = effectivePreAlertRadius,
                  distance <= outerRadius {
            triggerPreAlert(for: target, distance: distance)
        }
    }

    private func triggerPreAlert(for target: AlarmTarget, distance: Double) {
        hasTriggeredPreAlert = true
        persistArmedAlarm()
        preAlertBannerMessage = "Ön Uyarı: \(target.title) konumuna \(DistanceFormatter.format(distance)) kaldı."

        for region in locationManager.monitoredRegions where region.identifier == Self.preAlertRegionIdentifier {
            locationManager.stopMonitoring(for: region)
        }

        AlarmAudioManager.shared.playShortPreview(sound: settings.selectedSound) {}

        let content = makePreAlertNotificationContent(for: target, distance: distance)
        let request = UNNotificationRequest(
            identifier: Self.preAlertNotificationIdentifier,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func handlePreAlertRegionEntry() {
        guard state == .armed, !hasTriggeredPreAlert, let target else { return }
        let distance = userLocation?.distance(from: target.location) ?? effectivePreAlertRadius ?? radius
        triggerPreAlert(for: target, distance: distance)
    }

    private func persistArmedAlarm() {
        guard !Self.isRunningInPreviews, state == .armed, let target else { return }
        let snapshot = PersistedArmedAlarm(
            target: target,
            radius: radius,
            armedStartDate: armedStartDate ?? Date(),
            hasTriggeredPreAlert: hasTriggeredPreAlert,
            preAlertRadius: effectivePreAlertRadius
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: Self.persistedArmedAlarmKey)
        }
    }

    private func clearPersistedArmedAlarm() {
        UserDefaults.standard.removeObject(forKey: Self.persistedArmedAlarmKey)
    }

    private func restorePersistedArmedAlarm() {
        guard let data = UserDefaults.standard.data(forKey: Self.persistedArmedAlarmKey),
              let persisted = try? JSONDecoder().decode(PersistedArmedAlarm.self, from: data) else {
            return
        }
        target = persisted.target
        radius = min(AlarmRadius.max, max(AlarmRadius.min, persisted.radius))
        armedStartDate = persisted.armedStartDate
        hasTriggeredPreAlert = persisted.hasTriggeredPreAlert
        restoredPreAlertRadius = persisted.preAlertRadius
        state = .armed
        Task { @MainActor [weak self] in
            self?.startIfNeeded()
        }
    }

    private func consumeFreeQuotaOnce() {
        guard !didConsumeQuotaForCurrentTrip else { return }
        didConsumeQuotaForCurrentTrip = true
        subscriptionManager.recordCompletedFreeAlarm()
    }

    private func handleAuthorizationChange(_ status: CLAuthorizationStatus) {
        authorizationStatus = status

        switch status {
        case .notDetermined:
            if !hasRequestedInitialAuth {
                hasRequestedInitialAuth = true
                locationManager.requestWhenInUseAuthorization()
            }
        case .authorizedWhenInUse, .authorizedAlways:
            beginUpdatingLocation()
            if pendingArmAfterAuth {
                pendingArmAfterAuth = false
                armAlarm()
            }
        case .denied, .restricted:
            pendingArmAfterAuth = false
        @unknown default:
            break
        }
    }

    private func beginUpdatingLocation() {
        if userLocation == nil, let cached = locationManager.location {
            userLocation = cached
        }
        locationManager.startUpdatingLocation()
    }

    private func handleRegionEntry() {
        guard state == .armed else { return }
        triggerAlarm()
    }

    private func triggerAlarm() {
        guard state == .armed else { return }
        state = .ringing
        previewingSound = nil
        testPreviewTask?.cancel()
        testPreviewTask = nil
        consumeFreeQuotaOnce()

        let alarmTitle = target?.title ?? "Durağınıza Yaklaştınız!"
        let chosenSound = settings.selectedSound

        if chosenSound == .systemDefault, #available(iOS 26.0, *) {
            Task { [weak self] in
                let usedSystemAlarm = await SystemAlarmService.shared.triggerImmediateAlarm(title: alarmTitle)
                guard let self, self.state == .ringing else { return }
                if !usedSystemAlarm {
                    AlarmAudioManager.shared.startAlarm(sound: chosenSound)
                    self.sendImmediateWakeNotification()
                }
            }
        } else {
            AlarmAudioManager.shared.startAlarm(sound: chosenSound)
            sendImmediateWakeNotification()
        }
    }

    private func enableBackgroundLocationMonitoring() {
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.pausesLocationUpdatesAutomatically = false
        locationManager.showsBackgroundLocationIndicator = true
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 5
        locationManager.startUpdatingLocation()
    }

    private func stopMonitoringInfrastructure() {
        locationManager.allowsBackgroundLocationUpdates = false
        locationManager.pausesLocationUpdatesAutomatically = true
        locationManager.showsBackgroundLocationIndicator = false

        for region in locationManager.monitoredRegions
        where region.identifier == Self.regionIdentifier || region.identifier == Self.preAlertRegionIdentifier {
            locationManager.stopMonitoring(for: region)
        }

        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [
            Self.notificationIdentifier,
            Self.regionNotificationIdentifier,
            Self.preAlertNotificationIdentifier
        ])
        center.removeDeliveredNotifications(withIdentifiers: [
            Self.notificationIdentifier,
            Self.regionNotificationIdentifier,
            Self.preAlertNotificationIdentifier
        ])
    }

    private func registerGeofenceAndLocationNotification(for target: AlarmTarget, radius: Double) {
        let clampedRadius = min(radius, locationManager.maximumRegionMonitoringDistance)
        let region = CLCircularRegion(
            center: target.coordinate,
            radius: clampedRadius,
            identifier: Self.regionIdentifier
        )
        region.notifyOnEntry = true
        region.notifyOnExit = false

        if CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) {
            locationManager.startMonitoring(for: region)
        }

        let content = makeWakeNotificationContent(for: target)
        let trigger = UNLocationNotificationTrigger(region: region, repeats: false)
        let request = UNNotificationRequest(
            identifier: Self.regionNotificationIdentifier,
            content: content,
            trigger: trigger
        )
        UNUserNotificationCenter.current().add(request)

        if !hasTriggeredPreAlert,
           let outerRadius = effectivePreAlertRadius,
           outerRadius > radius {
            let clampedOuterRadius = min(outerRadius, locationManager.maximumRegionMonitoringDistance)
            if clampedOuterRadius > clampedRadius {
                let preAlertRegion = CLCircularRegion(
                    center: target.coordinate,
                    radius: clampedOuterRadius,
                    identifier: Self.preAlertRegionIdentifier
                )
                preAlertRegion.notifyOnEntry = true
                preAlertRegion.notifyOnExit = false

                if CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) {
                    locationManager.startMonitoring(for: preAlertRegion)
                }

                let preAlertContent = makePreAlertNotificationContent(for: target, distance: clampedOuterRadius)
                let preAlertTrigger = UNLocationNotificationTrigger(region: preAlertRegion, repeats: false)
                let preAlertRequest = UNNotificationRequest(
                    identifier: Self.preAlertNotificationIdentifier,
                    content: preAlertContent,
                    trigger: preAlertTrigger
                )
                UNUserNotificationCenter.current().add(preAlertRequest)
            }
        }
    }

    private func makePreAlertNotificationContent(for target: AlarmTarget, distance: Double) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Durağa Yaklaşıyorsunuz"
        content.body = "Hazırlanın! \(target.title) konumuna \(DistanceFormatter.format(distance)) kaldı."
        content.sound = UNNotificationSound(named: UNNotificationSoundName(settings.selectedSound.notificationFileName))
        content.interruptionLevel = .timeSensitive
        return content
    }

    private func sendImmediateWakeNotification() {
        guard let target else { return }
        let content = makeWakeNotificationContent(for: target)
        let request = UNNotificationRequest(
            identifier: Self.notificationIdentifier,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func makeWakeNotificationContent(for target: AlarmTarget) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Durağınıza Yaklaştınız!"
        content.body = "\(target.title) konumunun \(DistanceFormatter.format(radius)) çevresine girdiniz. Uyanma zamanı!"
        content.sound = UNNotificationSound(named: UNNotificationSoundName(settings.selectedSound.notificationFileName))
        content.interruptionLevel = .timeSensitive
        return content
    }

    private func reverseGeocode(coordinate: CLLocationCoordinate2D) {
        geocodeTask = Task { [weak self] in
            guard let self else { return }
            self.geocoder.cancelGeocode()
            let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            do {
                let placemarks = try await self.geocoder.reverseGeocodeLocation(location)
                guard !Task.isCancelled, let placemark = placemarks.first else { return }
                guard let current = self.target,
                      abs(current.latitude - coordinate.latitude) < 0.00001,
                      abs(current.longitude - coordinate.longitude) < 0.00001 else {
                    return
                }

                let primaryName = placemark.name
                    ?? placemark.thoroughfare
                    ?? placemark.subLocality
                    ?? placemark.locality
                    ?? "Seçilen Konum"

                let secondaryParts = [placemark.subLocality, placemark.locality]
                    .compactMap { $0 }
                    .filter { $0 != primaryName }
                let subtitle = secondaryParts.isEmpty ? current.subtitle : secondaryParts.joined(separator: ", ")

                self.target = AlarmTarget(
                    coordinate: coordinate,
                    title: primaryName,
                    subtitle: subtitle
                )
            } catch {
                // Keep coordinate fallback when offline or rate-limited.
            }
        }
    }
}

/// Nonisolated delegate bridge for CoreLocation and UserNotifications callbacks.
private final class DelegateProxy: NSObject, CLLocationManagerDelegate, UNUserNotificationCenterDelegate, @unchecked Sendable {
    var onLocations: (@MainActor ([CLLocation]) -> Void)?
    var onAuthorizationChange: (@MainActor (CLAuthorizationStatus) -> Void)?
    var onEnterRegion: (@MainActor (String) -> Void)?
    var onNotificationTap: (@MainActor (String) -> Void)?

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor [weak self] in
            self?.onLocations?(locations)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            self?.onAuthorizationChange?(status)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        let identifier = region.identifier
        Task { @MainActor [weak self] in
            self?.onEnterRegion?(identifier)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Best-effort: transient CLError.locationUnknown is expected while acquiring a fix.
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let identifier = notification.request.identifier
        if identifier == LocationAlarmManager.notificationIdentifier
            || identifier == LocationAlarmManager.regionNotificationIdentifier
            || identifier == LocationAlarmManager.preAlertNotificationIdentifier {
            completionHandler([.banner, .list])
        } else {
            completionHandler([.banner, .sound, .list])
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let identifier = response.notification.request.identifier
        Task { @MainActor [weak self] in
            self?.onNotificationTap?(identifier)
        }
        completionHandler()
    }
}
