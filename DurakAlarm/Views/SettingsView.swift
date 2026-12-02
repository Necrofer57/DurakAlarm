import SwiftUI
import StoreKit

/// Settings sheet for subscription status, theme selection, alarm sound, pre-alert circle, and legal docs.
struct SettingsView: View {
    @Bindable var settings: AppSettings
    @Bindable var alarmManager: LocationAlarmManager
    @Bindable var subscriptionManager: SubscriptionManager

    @Environment(\.dismiss) private var dismiss
    @State private var isPaywallPresented = false
    @State private var isManageSubscriptionsPresented = false
    @State private var isOfferCodeRedemptionPresented = false
    @State private var wasProBeforeOfferCode = false
    @State private var offerCodeAlertMessage: String?
    @State private var showRestoreResultAlert = false
    @State private var activeLegalDoc: LegalDocumentType?

    private var appVersionText: String {
        let shortVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(shortVersion) (\(buildNumber))"
    }

    var body: some View {
        NavigationStack {
            Form {
                if SubscriptionManager.isMonetizationEnabled {
                    subscriptionSection
                }
                appearanceSection
                alarmSoundSection
                preAlertSection
                legalSection
                #if DEBUG
                debugSection
                #endif
            }
            .navigationTitle("Ayarlar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tamam") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $isPaywallPresented) {
                PaywallView(subscriptionManager: subscriptionManager)
            }
            .sheet(item: $activeLegalDoc) { doc in
                LegalInfoView(document: doc)
            }
            .manageSubscriptionsSheet(isPresented: $isManageSubscriptionsPresented)
            .offerCodeRedemption(isPresented: $isOfferCodeRedemptionPresented) { result in
                Task {
                    if let message = await subscriptionManager.handleOfferCodeRedemption(
                        result: result,
                        wasProBeforeRedemption: wasProBeforeOfferCode
                    ) {
                        offerCodeAlertMessage = message
                    }
                }
            }
            .alert(
                "Promosyon Kodu",
                isPresented: Binding(
                    get: { offerCodeAlertMessage != nil },
                    set: { if !$0 { offerCodeAlertMessage = nil } }
                )
            ) {
                Button("Tamam", role: .cancel) {
                    offerCodeAlertMessage = nil
                }
            } message: {
                Text(offerCodeAlertMessage ?? "")
            }
            .alert("Satın Almaları Geri Yükle", isPresented: $showRestoreResultAlert) {
                Button("Tamam", role: .cancel) {}
            } message: {
                Text(subscriptionManager.statusMessage ?? "")
            }
        }
        .preferredColorScheme(settings.theme.colorScheme)
        .onDisappear {
            alarmManager.stopSoundPreview()
        }
    }

    private var subscriptionSection: some View {
        Section("Abonelik") {
            if subscriptionManager.hasProAccess {
                HStack(spacing: 12) {
                    Image(systemName: "crown.fill")
                        .font(.title3)
                        .foregroundStyle(.indigo)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("DurakAlarm Pro Aktif")
                            .font(.body.weight(.semibold))
                        Text("Sınırsız alarm, favori durak ve ön uyarı açık.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if subscriptionManager.isLifetimePro {
                        Text("Ömür Boyu")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.indigo)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.indigo.opacity(0.14), in: Capsule())
                    } else {
                        Button("Aboneliği Yönet") {
                            isManageSubscriptionsPresented = true
                        }
                        .font(.caption.weight(.semibold))
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ücretsiz Plan")
                                .font(.body.weight(.semibold))
                            Text("Bu ay kalan ücretsiz alarm: \(subscriptionManager.remainingFreeAlarms)/\(SubscriptionManager.freeAlarmsPerMonth)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Pro'ya Yükselt") {
                            isPaywallPresented = true
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.indigo)
                        .controlSize(.small)
                    }
                }
                .padding(.vertical, 2)
            }

            if !subscriptionManager.isLifetimePro {
                Button {
                    wasProBeforeOfferCode = subscriptionManager.isPro
                    isOfferCodeRedemptionPresented = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "ticket.fill")
                            .font(.body)
                            .foregroundStyle(.indigo)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Promosyon Kodu Kullan")
                                .font(.body)
                                .foregroundStyle(.primary)
                            Text("Davet veya kampanya kodunuzu girin.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var appearanceSection: some View {
        Section {
            Picker("Tema", selection: $settings.theme) {
                ForEach(AppTheme.allCases) { theme in
                    Label(theme.title, systemImage: theme.iconName)
                        .tag(theme)
                }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Görünüm")
        } footer: {
            Text(settings.theme.description)
        }
    }

    private var alarmSoundSection: some View {
        Section {
            ForEach(AlarmSoundOption.allCases) { option in
                let isSelected = settings.selectedSound == option
                let isPreviewing = alarmManager.previewingSound == option

                HStack(spacing: 12) {
                    Button {
                        settings.selectedSound = option
                        alarmManager.previewSound(option)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: option.iconName)
                                .font(.title3)
                                .foregroundStyle(isSelected ? .indigo : .secondary)
                                .frame(width: 28)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.title)
                                    .font(.body.weight(isSelected ? .semibold : .regular))
                                    .foregroundStyle(.primary)

                                Text(option.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 4)

                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.indigo)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        alarmManager.previewSound(option)
                    } label: {
                        Image(systemName: isPreviewing ? "stop.circle.fill" : "play.circle.fill")
                            .font(.title3)
                            .foregroundStyle(isPreviewing ? .orange : .indigo.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isPreviewing ? "Önizlemeyi durdur" : "\(option.title) sesini dinle")
                }
                .padding(.vertical, 2)
            }
        } header: {
            Text("Alarm Sesi")
        } footer: {
            Text(
                SubscriptionManager.isMonetizationEnabled
                    ? "Tüm alarm sesleri ücretsizdir. Seçtiğiniz sese dokunarak hemen dinleyebilirsiniz."
                    : "Seçtiğiniz sese dokunarak hemen dinleyebilirsiniz."
            )
        }
    }

    private var preAlertSection: some View {
        Section {
            if subscriptionManager.hasProAccess {
                Toggle("Çift Çember Ön Uyarı", isOn: $settings.preAlertEnabled)
                    .tint(.orange)

                if settings.preAlertEnabled {
                    Picker("Ön Uyarı Mesafesi", selection: $settings.preAlertExtraDistance) {
                        ForEach(AppSettings.preAlertExtraDistancePresets, id: \.self) { extra in
                            Text("+\(DistanceFormatter.format(extra))")
                                .tag(extra)
                        }
                    }
                }
            } else {
                Button {
                    isPaywallPresented = true
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("Çift Çember Ön Uyarı")
                                    .foregroundStyle(.primary)
                                Text("PRO")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(.indigo, in: Capsule())
                                    .foregroundStyle(.white)
                            }
                            Text("Ana alarmdan önce hazırlanma uyarısı alın.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text("Ön Uyarı Çemberi")
        } footer: {
            Text("Açık olduğunda ana alarm çemberinin dışında ek bir uyarı çemberi oluşturulur.")
        }
    }

    private var legalSection: some View {
        Section {
            Button("Gizlilik Politikası") {
                activeLegalDoc = .privacy
            }
            Button("Kullanım Koşulları") {
                activeLegalDoc = .terms
            }
            if SubscriptionManager.isMonetizationEnabled {
                if let eulaURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/") {
                    Link("Apple Standart EULA", destination: eulaURL)
                }
                Button {
                    Task {
                        await subscriptionManager.restorePurchases()
                        showRestoreResultAlert = true
                    }
                } label: {
                    HStack {
                        Text("Satın Almaları Geri Yükle")
                        Spacer()
                        if subscriptionManager.isPurchasing {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
                }
                .disabled(subscriptionManager.isPurchasing)
            }
        } header: {
            Text("Gizlilik ve Koşullar")
        } footer: {
            Text("DurakAlarm • Sürüm \(appVersionText)")
        }
    }

    #if DEBUG
    private var debugSection: some View {
        Section("Test Araçları (DEBUG)") {
            if SubscriptionManager.isMonetizationEnabled {
                Toggle(
                    "Pro Modu Simüle Et",
                    isOn: Binding(
                        get: { subscriptionManager.hasProAccess },
                        set: { subscriptionManager.debugSetPro($0) }
                    )
                )
                Button("Aylık Ücretsiz Hakkı Sıfırla (1/1)") {
                    subscriptionManager.debugResetMonthlyQuota()
                }
            }
            Button("Karşılama Ekranını Tekrar Göster") {
                settings.hasCompletedOnboarding = false
                dismiss()
            }
        }
    }
    #endif
}
