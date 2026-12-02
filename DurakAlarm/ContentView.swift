import SwiftUI
import MapKit
import CoreLocation
import UIKit

/// Main map-driven interface for selecting a destination, tuning the geofence circle, and arming the wake-up alarm.
struct ContentView: View {
    @Bindable var alarmManager: LocationAlarmManager
    @Bindable var settings: AppSettings
    @Bindable var subscriptionManager: SubscriptionManager
    @Bindable var favoritesStore: FavoriteStopsStore
    @State private var searchManager = PlaceSearchManager()
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 41.0082, longitude: 28.9784),
            latitudinalMeters: 15_000,
            longitudinalMeters: 15_000
        )
    )
    @State private var isHybridMap = false
    @State private var hasCenteredOnUser = false
    @State private var showInsideCircleAlert = false
    @State private var isSearchActive = false
    @State private var isSettingsPresented = false
    @State private var isPaywallPresented = false
    @State private var isSaveFavoritePresented = false
    @State private var pendingPaywallAfterSearchDismiss = false

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            mapLayer
                .background(Color(.systemGroupedBackground))

            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    topOverlay
                    locationStatusPill
                }
                .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 16)
                .padding(.top, 8)

                Spacer()

                HStack {
                    if horizontalSizeClass == .regular {
                        Spacer()
                    }
                    BottomControlPanel(
                        manager: alarmManager,
                        subscriptionManager: subscriptionManager,
                        favoritesStore: favoritesStore,
                        onConfirmInsideCircle: {
                            showInsideCircleAlert = true
                        },
                        onOpenPaywall: {
                            if SubscriptionManager.isMonetizationEnabled {
                                isPaywallPresented = true
                            }
                        },
                        onSaveFavorite: {
                            if subscriptionManager.canAddFavorite(currentCount: favoritesStore.stops.count) {
                                isSaveFavoritePresented = true
                            } else {
                                isPaywallPresented = true
                            }
                        },
                        onSelectFavorite: { stop in
                            alarmManager.selectFavorite(stop)
                            centerCamera(on: stop.coordinate, spanMeters: max(stop.radius * 3.2, 1800))
                        }
                    )
                    if horizontalSizeClass == .regular {
                        Spacer()
                    }
                }
                .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 14)
                .padding(.bottom, 12)
            }
        }
        .task {
            if settings.hasCompletedOnboarding {
                alarmManager.startIfNeeded()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                alarmManager.refreshDeviceVolume()
            }
        }
        .onChange(of: alarmManager.state) { _, newState in
            if newState == .armed || newState == .ringing {
                isSearchActive = false
            }
        }
        .sheet(isPresented: $isSearchActive, onDismiss: {
            searchManager.clear()
            if pendingPaywallAfterSearchDismiss {
                pendingPaywallAfterSearchDismiss = false
                isPaywallPresented = true
            }
        }) {
            PlaceSearchSheet(
                searchManager: searchManager,
                favoritesStore: favoritesStore,
                onSelect: { coordinate, title, subtitle in
                    alarmManager.selectLocation(coordinate, title: title, subtitle: subtitle)
                    centerCamera(on: coordinate, spanMeters: max(alarmManager.radius * 3.2, 1800))
                },
                onSelectFavorite: { stop in
                    alarmManager.selectFavorite(stop)
                    centerCamera(on: stop.coordinate, spanMeters: max(stop.radius * 3.2, 1800))
                },
                onSaveAsFavorite: { coordinate, title, subtitle in
                    if let existing = favoritesStore.matchingStop(near: coordinate) {
                        favoritesStore.remove(id: existing.id)
                    } else if subscriptionManager.canAddFavorite(currentCount: favoritesStore.stops.count) {
                        let newStop = FavoriteStop(
                            name: title,
                            subtitle: subtitle,
                            coordinate: coordinate,
                            radius: alarmManager.radius,
                            iconName: FavoriteStopIcon.transit.rawValue
                        )
                        favoritesStore.add(newStop)
                    } else {
                        pendingPaywallAfterSearchDismiss = true
                        isSearchActive = false
                    }
                }
            )
        }
        .sheet(isPresented: $isSettingsPresented) {
            SettingsView(
                settings: settings,
                alarmManager: alarmManager,
                subscriptionManager: subscriptionManager
            )
        }
        .sheet(isPresented: $isPaywallPresented) {
            PaywallView(subscriptionManager: subscriptionManager)
        }
        .sheet(isPresented: $isSaveFavoritePresented) {
            if let target = alarmManager.target {
                SaveFavoriteSheet(target: target, radius: alarmManager.radius) { name, iconName in
                    let newStop = FavoriteStop(
                        name: name,
                        subtitle: target.subtitle,
                        coordinate: target.coordinate,
                        radius: alarmManager.radius,
                        iconName: iconName
                    )
                    favoritesStore.add(newStop)
                }
            }
        }
        .fullScreenCover(
            isPresented: Binding(
                get: { !settings.hasCompletedOnboarding },
                set: { if !$0 { settings.hasCompletedOnboarding = true } }
            )
        ) {
            OnboardingView {
                settings.hasCompletedOnboarding = true
                alarmManager.startIfNeeded()
            }
            .preferredColorScheme(settings.theme.colorScheme)
        }
        .onChange(of: alarmManager.userLocation, initial: true) { _, newLocation in
            guard !hasCenteredOnUser, let newLocation, alarmManager.target == nil else { return }
            hasCenteredOnUser = true
            centerCamera(on: newLocation.coordinate, spanMeters: 2000)
        }
        .fullScreenCover(
            isPresented: Binding(
                get: { alarmManager.state == .ringing },
                set: { _ in }
            )
        ) {
            AlarmRingingView(
                target: alarmManager.target,
                remainingDistance: alarmManager.distanceToCenter,
                onStop: {
                    alarmManager.stopRinging()
                }
            )
            .interactiveDismissDisabled(true)
        }
        .alert(
            "Konum İzni Gerekli",
            isPresented: Binding(
                get: { alarmManager.permissionAlertMessage != nil },
                set: { if !$0 { alarmManager.permissionAlertMessage = nil } }
            )
        ) {
            Button("Ayarları Aç") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
                alarmManager.permissionAlertMessage = nil
            }
            Button("İptal", role: .cancel) {
                alarmManager.permissionAlertMessage = nil
            }
        } message: {
            Text(alarmManager.permissionAlertMessage ?? "")
        }
        .alert("Zaten Çemberin İçindesiniz", isPresented: $showInsideCircleAlert) {
            Button("Yine de Kur") {
                alarmManager.armAlarm()
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Mevcut konumunuz seçili çemberin içinde görünüyor. Alarmı şimdi kurarsanız hemen çalacaktır.")
        }
    }

    // MARK: - Map Layer

    private var mapLayer: some View {
        MapReader { proxy in
            Map(position: $cameraPosition) {
                if let userLocation = alarmManager.userLocation {
                    Annotation("Konumunuz", coordinate: userLocation.coordinate, anchor: .center) {
                        UserLocationBeacon()
                    }

                    if let target = alarmManager.target {
                        MapPolyline(coordinates: [userLocation.coordinate, target.coordinate])
                            .stroke(
                                circleTint.opacity(0.7),
                                style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [7, 6])
                            )
                    }
                } else {
                    UserAnnotation()
                }

                if let target = alarmManager.target {
                    if let outerRadius = alarmManager.activePreAlertRadius {
                        MapCircle(center: target.coordinate, radius: outerRadius)
                            .foregroundStyle(.orange.opacity(0.08))
                            .stroke(.orange.opacity(0.8), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                    }

                    MapCircle(center: target.coordinate, radius: alarmManager.radius)
                        .foregroundStyle(circleTint.opacity(0.22))
                        .stroke(circleTint, lineWidth: 2.5)

                    Annotation(target.title, coordinate: target.coordinate) {
                        destinationMarker
                    }
                }
            }
            .mapStyle(
                isHybridMap
                    ? .hybrid(elevation: .realistic)
                    : .standard(
                        elevation: .realistic,
                        pointsOfInterest: .including([.publicTransport, .airport, .hospital, .university])
                    )
            )
            .mapControls {
                MapCompass()
                MapScaleView()
            }
            .onTapGesture { screenPoint in
                guard alarmManager.state == .idle || alarmManager.state == .configuring else { return }
                guard let coordinate = proxy.convert(screenPoint, from: .local) else { return }
                alarmManager.selectLocation(coordinate)
            }
            .onMapCameraChange(frequency: .onEnd) { context in
                searchManager.updateRegion(context.region)
            }
        }
        .ignoresSafeArea(edges: .all)
    }

    private var destinationMarker: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .fill(.white)
                    .frame(width: 34, height: 34)
                    .shadow(color: .black.opacity(0.25), radius: 4, y: 2)

                Image(systemName: alarmManager.state == .armed ? "alarm.fill" : "mappin.circle.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(circleTint)
            }

            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 10))
                .foregroundStyle(.white)
                .offset(y: -4)
        }
    }

    // MARK: - Top Overlay

    private var topOverlay: some View {
        HStack(alignment: .top, spacing: 10) {
            if alarmManager.state == .idle || alarmManager.state == .configuring {
                SearchTriggerButton {
                    isSearchActive = true
                }
                .frame(maxWidth: horizontalSizeClass == .regular ? 440 : .infinity)
            }

            Spacer(minLength: 0)

            VStack(spacing: 10) {
                mapActionButton(
                    icon: "location.fill",
                    tint: .blue,
                    accessibilityLabel: "Konumuma odaklan"
                ) {
                    if let userCoordinate = alarmManager.userLocation?.coordinate {
                        centerCamera(on: userCoordinate, spanMeters: 1200)
                    } else {
                        alarmManager.requestLocationPermission()
                        cameraPosition = .userLocation(fallback: .automatic)
                    }
                }

                if let userLocation = alarmManager.userLocation, let target = alarmManager.target {
                    mapActionButton(
                        icon: "arrow.up.left.and.arrow.down.right",
                        tint: .indigo,
                        accessibilityLabel: "Konumum ve hedefi birlikte göster"
                    ) {
                        let visibleRadius = max(alarmManager.radius, alarmManager.activePreAlertRadius ?? alarmManager.radius)
                        fitCamera(userCoordinate: userLocation.coordinate, target: target, radius: visibleRadius)
                    }
                }

                mapActionButton(
                    icon: isHybridMap ? "map.fill" : "globe.americas.fill",
                    tint: .primary,
                    accessibilityLabel: "Harita görünümünü değiştir"
                ) {
                    isHybridMap.toggle()
                }

                mapActionButton(
                    icon: alarmManager.isTestingAlarm ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    tint: alarmManager.isTestingAlarm ? .orange : .primary,
                    accessibilityLabel: "Alarm sesini test et"
                ) {
                    alarmManager.toggleTestAlarm()
                }

                mapActionButton(
                    icon: "gearshape.fill",
                    tint: .primary,
                    accessibilityLabel: "Ayarlar"
                ) {
                    isSettingsPresented = true
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func mapActionButton(
        icon: String,
        tint: Color,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(.primary.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }

    private var circleTint: Color {
        switch alarmManager.state {
        case .idle, .configuring:
            return .indigo
        case .armed:
            return .green
        case .ringing:
            return .red
        }
    }

    @ViewBuilder
    private var locationStatusPill: some View {
        if alarmManager.isLocationDenied {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "location.slash.fill")
                        .foregroundStyle(.orange)
                    Text("Konum izni kapalı • Aç")
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(.orange.opacity(0.4), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        } else if alarmManager.userLocation == nil,
                  alarmManager.authorizationStatus == .authorizedWhenInUse || alarmManager.authorizationStatus == .authorizedAlways {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.mini)
                Text("Konumunuz alınıyor...")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(.primary.opacity(0.08), lineWidth: 1)
            )
        }
    }

    private func centerCamera(on coordinate: CLLocationCoordinate2D, spanMeters: Double) {
        withAnimation(.easeInOut(duration: 0.45)) {
            cameraPosition = .region(
                MKCoordinateRegion(
                    center: coordinate,
                    latitudinalMeters: spanMeters,
                    longitudinalMeters: spanMeters
                )
            )
        }
    }

    private func fitCamera(userCoordinate: CLLocationCoordinate2D, target: AlarmTarget, radius: Double) {
        let radiusLatDelta = (radius / 111_000.0) * 1.35
        let cosLat = max(0.2, abs(cos(target.latitude * .pi / 180.0)))
        let radiusLonDelta = (radius / (111_000.0 * cosLat)) * 1.35

        let minLat = min(userCoordinate.latitude, target.latitude - radiusLatDelta)
        let maxLat = max(userCoordinate.latitude, target.latitude + radiusLatDelta)
        let minLon = min(userCoordinate.longitude, target.longitude - radiusLonDelta)
        let maxLon = max(userCoordinate.longitude, target.longitude + radiusLonDelta)

        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2.0,
            longitude: (minLon + maxLon) / 2.0
        )
        let span = MKCoordinateSpan(
            latitudeDelta: max((maxLat - minLat) * 1.45, 0.008),
            longitudeDelta: max((maxLon - minLon) * 1.45, 0.008)
        )

        withAnimation(.easeInOut(duration: 0.45)) {
            cameraPosition = .region(MKCoordinateRegion(center: center, span: span))
        }
    }
}

/// Pulsing blue beacon representing the user's live position on the map.
private struct UserLocationBeacon: View {
    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle()
                .fill(.blue.opacity(pulse ? 0.08 : 0.28))
                .frame(width: pulse ? 42 : 24, height: pulse ? 42 : 24)
                .animation(.easeOut(duration: 1.6).repeatForever(autoreverses: false), value: pulse)

            Circle()
                .fill(.white)
                .frame(width: 20, height: 20)
                .shadow(color: .black.opacity(0.25), radius: 4, y: 1)

            Circle()
                .fill(.blue)
                .frame(width: 14, height: 14)
        }
        .onAppear {
            pulse = true
        }
    }
}

#Preview {
    let previewSettings = AppSettings()
    let previewSubs = SubscriptionManager()
    ContentView(
        alarmManager: LocationAlarmManager(settings: previewSettings, subscriptionManager: previewSubs),
        settings: previewSettings,
        subscriptionManager: previewSubs,
        favoritesStore: FavoriteStopsStore()
    )
}
