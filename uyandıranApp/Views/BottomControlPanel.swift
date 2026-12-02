import SwiftUI
import UIKit

/// Adaptive bottom control panel for choosing radius, arming, and monitoring the transit alarm.
struct BottomControlPanel: View {
    @Bindable var manager: LocationAlarmManager
    @Bindable var subscriptionManager: SubscriptionManager
    @Bindable var favoritesStore: FavoriteStopsStore
    var onConfirmInsideCircle: () -> Void
    var onOpenPaywall: () -> Void
    var onSaveFavorite: () -> Void
    var onSelectFavorite: (FavoriteStop) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var pulseAnimation = false

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    var body: some View {
        VStack(spacing: 14) {
            switch manager.state {
            case .idle:
                idleContent
            case .configuring:
                configuringContent
            case .armed:
                armedContent
            case .ringing:
                EmptyView()
            }
        }
        .padding(18)
        .frame(maxWidth: isRegularWidth ? 440 : .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.16), radius: 18, y: 6)
    }

    // MARK: - Idle State

    private var idleContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(.indigo.opacity(0.15))
                        .frame(width: 46, height: 46)
                    Image(systemName: "tram.fill")
                        .font(.title3)
                        .foregroundStyle(.indigo)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Varış noktanızı seçin")
                        .font(.headline)

                    Text("Haritada inmek istediğiniz yere dokunun veya yukarıdan durak arayın.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            if !favoritesStore.stops.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(favoritesStore.stops) { stop in
                            Button {
                                onSelectFavorite(stop)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: stop.iconName)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.indigo)
                                    Text(stop.name)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                    Text("• \(DistanceFormatter.format(stop.radius))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .background(.primary.opacity(0.06), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            quotaBanner
        }
    }

    @ViewBuilder
    private var quotaBanner: some View {
        if SubscriptionManager.isMonetizationEnabled {
            if subscriptionManager.hasProAccess {
                HStack(spacing: 6) {
                    Image(systemName: "crown.fill")
                        .font(.caption2)
                        .foregroundStyle(.indigo)
                    Text("Pro • Sınırsız Alarm")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.indigo)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.indigo.opacity(0.12), in: Capsule())
            } else {
                Button(action: onOpenPaywall) {
                    HStack(spacing: 6) {
                        Image(systemName: subscriptionManager.remainingFreeAlarms > 0 ? "alarm" : "crown.fill")
                            .font(.caption2)
                            .foregroundStyle(
                                subscriptionManager.remainingFreeAlarms > 0
                                    ? AnyShapeStyle(.secondary)
                                    : AnyShapeStyle(.orange)
                            )
                        Text(
                            subscriptionManager.remainingFreeAlarms > 0
                                ? "Bu ay \(subscriptionManager.remainingFreeAlarms)/\(SubscriptionManager.freeAlarmsPerMonth) ücretsiz alarm"
                                : "Ücretsiz aylık hakkınız doldu • Pro'ya Geç"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(
                            subscriptionManager.remainingFreeAlarms > 0
                                ? AnyShapeStyle(.secondary)
                                : AnyShapeStyle(.orange)
                        )
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        (subscriptionManager.remainingFreeAlarms > 0 ? Color.primary.opacity(0.05) : Color.orange.opacity(0.14)),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Configuring State

    private var configuringContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let target = manager.target {
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(.indigo.opacity(0.15))
                            .frame(width: 40, height: 40)
                        Image(systemName: "mappin.and.ellipse")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.indigo)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(target.title)
                            .font(.headline)
                            .lineLimit(2)

                        HStack(spacing: 6) {
                            if let subtitle = target.subtitle, !subtitle.isEmpty {
                                Text(subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            if let distance = manager.distanceToCenter {
                                if target.subtitle?.isEmpty == false {
                                    Text("•")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Text("\(DistanceFormatter.format(distance)) uzakta")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.indigo)
                            }
                        }
                    }

                    Spacer(minLength: 8)

                    if let target = manager.target {
                        let existingFav = favoritesStore.matchingStop(near: target.coordinate)
                        Button {
                            if let existingFav {
                                favoritesStore.remove(id: existingFav.id)
                            } else {
                                onSaveFavorite()
                            }
                        } label: {
                            Image(systemName: existingFav != nil ? "star.fill" : "star")
                                .font(.title3)
                                .foregroundStyle(existingFav != nil ? .orange : .secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(existingFav != nil ? "Favoriden çıkar" : "Favori durak olarak kaydet")
                    }

                    Button {
                        manager.clearSelection()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Seçimi temizle")
                }
            }

            Divider()

            // Radius slider + quick presets
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Çember Yarıçapı", systemImage: "circle.dashed")
                        .font(.subheadline.weight(.semibold))

                    Spacer()

                    Text(DistanceFormatter.format(manager.radius))
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(.indigo)
                }

                Slider(
                    value: Binding(
                        get: { manager.radius },
                        set: { manager.updateRadius($0) }
                    ),
                    in: AlarmRadius.min...AlarmRadius.max,
                    step: AlarmRadius.step
                )
                .tint(.indigo)

                HStack(spacing: 8) {
                    ForEach(AlarmRadius.presets, id: \.self) { preset in
                        let isSelected = abs(manager.radius - preset) < 1
                        Button {
                            withAnimation(.snappy(duration: 0.2)) {
                                manager.updateRadius(preset)
                            }
                        } label: {
                            Text(DistanceFormatter.format(preset))
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(
                                    isSelected ? Color.indigo : Color.primary.opacity(0.07),
                                    in: Capsule()
                                )
                                .foregroundStyle(isSelected ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                preAlertControlRow
            }

            if manager.isUserAlreadyInsideCircle {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("Şu an seçili çemberin içindesiniz. Yarıçapı küçültün veya daha uzak bir nokta seçin.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if manager.isDeviceVolumeLow {
                lowVolumeNotice
            }

            Button {
                if !subscriptionManager.canArmNewAlarm {
                    onOpenPaywall()
                } else if manager.isUserAlreadyInsideCircle {
                    onConfirmInsideCircle()
                } else {
                    manager.armAlarm()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: subscriptionManager.canArmNewAlarm ? "alarm.waves.left.and.right.fill" : "crown.fill")
                    Text(subscriptionManager.canArmNewAlarm ? "Tamam" : "Pro'ya Geç ve Kur")
                        .fontWeight(.bold)
                }
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(
                    LinearGradient(
                        colors: [.indigo, .blue],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Armed State

    private var armedContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 8) {
                    Circle()
                        .fill(.green)
                        .frame(width: 10, height: 10)
                        .scaleEffect(pulseAnimation ? 1.3 : 0.85)
                        .opacity(pulseAnimation ? 0.7 : 1.0)
                        .animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true), value: pulseAnimation)
                        .onAppear { pulseAnimation = true }
                        .onDisappear { pulseAnimation = false }

                    Text("Alarm Aktif • Uyuyabilirsiniz")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.green)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.green.opacity(0.14), in: Capsule())

                Spacer()

                Text("\(DistanceFormatter.format(manager.radius)) yarıçap")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.primary.opacity(0.06), in: Capsule())
            }

            if let target = manager.target {
                Text(target.title)
                    .font(.headline)
                    .lineLimit(1)
            }

            HStack(spacing: 12) {
                distanceMetricCard(
                    title: "Çembere Kalan",
                    value: manager.distanceToCircleEdge.map { DistanceFormatter.format($0) } ?? "Hesaplanıyor...",
                    accent: .green
                )

                distanceMetricCard(
                    title: "Merkeze",
                    value: manager.distanceToCenter.map { DistanceFormatter.format($0) } ?? "—",
                    accent: .primary
                )
            }

            if let preAlertMessage = manager.preAlertBannerMessage {
                HStack(spacing: 8) {
                    Image(systemName: "bell.badge.fill")
                        .foregroundStyle(.orange)
                    Text(preAlertMessage)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if manager.isDeviceVolumeLow {
                lowVolumeNotice
            }

            if manager.needsAlwaysPermissionUpgrade {
                HStack(spacing: 10) {
                    Image(systemName: "location.fill.viewfinder")
                        .foregroundStyle(.orange)
                    Text("Ekran kapalıyken kesintisiz takip için konum iznini 'Her Zaman' yapın.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button("Ayarlar") {
                        openAppSettings()
                    }
                    .font(.caption.weight(.semibold))
                }
                .padding(10)
                .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            Button(role: .destructive) {
                manager.cancelAlarm()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "xmark.octagon.fill")
                    Text("Alarmı İptal Et")
                        .fontWeight(.semibold)
                }
                .font(.subheadline)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var preAlertControlRow: some View {
        if subscriptionManager.hasProAccess {
            Toggle(
                isOn: Binding(
                    get: { manager.settings.preAlertEnabled },
                    set: { manager.settings.preAlertEnabled = $0 }
                )
            ) {
                HStack(spacing: 6) {
                    Image(systemName: "circle.circle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                    Text("Ön Uyarı (+\(DistanceFormatter.format(manager.settings.preAlertExtraDistance)))")
                        .font(.caption.weight(.medium))
                }
            }
            .tint(.orange)
            .padding(.top, 2)
        } else {
            Button(action: onOpenPaywall) {
                HStack(spacing: 8) {
                    Image(systemName: "circle.circle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                    Text("Çift Çember Ön Uyarı")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text("PRO")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.indigo, in: Capsule())
                        .foregroundStyle(.white)
                    Spacer()
                }
                .padding(.top, 2)
            }
            .buttonStyle(.plain)
        }
    }

    private var lowVolumeNotice: some View {
        HStack(spacing: 8) {
            Image(systemName: "speaker.wave.1.fill")
                .foregroundStyle(.orange)
            Text("Telefonun ses seviyesi düşük (%\(Int((manager.deviceVolume * 100).rounded()))). Uyandırması için yan tuşlarla sesi yükseltin.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func distanceMetricCard(title: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
