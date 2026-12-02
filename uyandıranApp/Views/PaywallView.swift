import SwiftUI

/// Paywall sheet presenting DurakAlarm Pro plans, benefits, restore purchases, and legal links.
struct PaywallView: View {
    @Bindable var subscriptionManager: SubscriptionManager

    @Environment(\.dismiss) private var dismiss
    @State private var selectedPlan: ProPlan = .yearly
    @State private var activeLegalDoc: LegalDocumentType?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    headerCard
                    benefitsCard
                    plansSection
                    purchaseActionSection
                    footerLinks
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Kapat")
                }
            }
            .sheet(item: $activeLegalDoc) { doc in
                LegalInfoView(document: doc)
            }
            .task {
                if !subscriptionManager.hasLoadedProducts {
                    await subscriptionManager.loadProducts()
                }
            }
        }
    }

    private var headerCard: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [.indigo, .purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 72, height: 72)
                    .shadow(color: .indigo.opacity(0.35), radius: 14, y: 6)

                Image(systemName: "crown.fill")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)
            }

            Text("DurakAlarm Pro")
                .font(.title.weight(.bold))

            Text("Ayda 1–2 otobüs bileti fiyatına her yolculukta durak kaçırma korkusu olmadan rahatça uyu.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
        }
        .padding(.top, 8)
    }

    private var benefitsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            benefitRow(
                icon: "infinity",
                color: .indigo,
                title: "Sınırsız Konum Alarmı",
                subtitle: "Aylık 1 alarm sınırı olmadan her gün, her yolculukta kullan."
            )
            Divider()
            benefitRow(
                icon: "star.fill",
                color: .orange,
                title: "Sınırsız Favori Durak",
                subtitle: "Ev, İş, Okul duraklarını kaydet; tek dokunuşla alarm kur."
            )
            Divider()
            benefitRow(
                icon: "circle.circle.fill",
                color: .blue,
                title: "Çift Çember Ön Uyarı",
                subtitle: "Ana alarmdan önce dış çemberde hazırlanma uyarısı al."
            )
            Divider()
            benefitRow(
                icon: "moon.zzz.fill",
                color: .purple,
                title: "Ekran Kilitliyken Kesintisiz Takip",
                subtitle: "Arka planda hassas konum izleme ve yüksek sesli uyandırma koruması."
            )
        }
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func benefitRow(icon: String, color: Color, title: String, subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(color.opacity(0.15))
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(color)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }

    private var plansSection: some View {
        VStack(spacing: 10) {
            if subscriptionManager.isLoadingProducts {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Fiyatlar yükleniyor...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } else if !subscriptionManager.hasLoadedProducts {
                HStack(spacing: 8) {
                    if let loadError = subscriptionManager.productLoadError {
                        Text(loadError)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button("Fiyatları Yenile") {
                        Task {
                            await subscriptionManager.loadProducts()
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.indigo)
                }
                .padding(.vertical, 2)
            }

            ForEach(ProPlan.allCases) { plan in
                let isSelected = selectedPlan == plan
                Button {
                    withAnimation(.snappy(duration: 0.18)) {
                        selectedPlan = plan
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text(plan.title)
                                        .font(.headline)
                                        .foregroundStyle(.primary)

                                    if let badge = plan.badge {
                                        Text(badge)
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(plan == .yearly ? Color.indigo : Color.secondary.opacity(0.2), in: Capsule())
                                            .foregroundStyle(plan == .yearly ? .white : .primary)
                                    }
                                }

                                Text(subscriptionManager.subtitle(for: plan))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 8)

                            Text(subscriptionManager.displayPriceWithPeriod(for: plan))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(isSelected ? .indigo : .primary)
                        }
                    }
                    .padding(16)
                    .background(
                        Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(isSelected ? Color.indigo : Color.primary.opacity(0.08), lineWidth: isSelected ? 2.2 : 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var purchaseActionSection: some View {
        VStack(spacing: 10) {
            if let message = subscriptionManager.statusMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }

            Button {
                Task {
                    let purchased = await subscriptionManager.purchase(selectedPlan)
                    if purchased {
                        dismiss()
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    if subscriptionManager.isPurchasing {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(subscriptionManager.ctaTitle(for: selectedPlan))
                        .fontWeight(.bold)
                }
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    LinearGradient(
                        colors: [.indigo, .blue],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
                .shadow(color: .indigo.opacity(0.3), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .disabled(subscriptionManager.isPurchasing)

            Text(subscriptionManager.billingDisclosure(for: selectedPlan))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 6)
        }
    }

    private var footerLinks: some View {
        HStack(spacing: 12) {
            Button("Satın Almaları Geri Yükle") {
                Task {
                    await subscriptionManager.restorePurchases()
                    if subscriptionManager.isPro {
                        dismiss()
                    }
                }
            }
            .disabled(subscriptionManager.isPurchasing)

            Text("•")
                .foregroundStyle(.secondary)

            Button("Gizlilik Politikası") {
                activeLegalDoc = .privacy
            }

            Text("•")
                .foregroundStyle(.secondary)

            Button("Kullanım Koşulları (EULA)") {
                activeLegalDoc = .terms
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .padding(.top, 4)
    }
}

/// Legal document categories required on App Store subscription paywalls and settings.
enum LegalDocumentType: String, Identifiable {
    case privacy
    case terms

    var id: String { rawValue }

    var title: String {
        switch self {
        case .privacy: return "Gizlilik Politikası"
        case .terms: return "Kullanım Koşulları"
        }
    }

    var sections: [(heading: String, body: String)] {
        switch self {
        case .privacy:
            var items: [(heading: String, body: String)] = [
                (
                    "Konum Verileriniz Cihazınızda Kalır",
                    "DurakAlarm hiçbir sunucuya, veritabanına veya üçüncü taraf analiz servisine bağlanmaz. Ön planda ve arka planda alınan konum bilgileriniz ile kayıtlı favori duraklarınız yalnızca kendi cihazınızda işlenir ve yerel olarak saklanır."
                ),
                (
                    "Harita ve Adres Arama",
                    "Harita görüntüsü ve durak/adres aramaları Apple'ın yerleşik MapKit servisi üzerinden doğrudan cihazınızdan gerçekleştirilir."
                )
            ]
            if SubscriptionManager.isMonetizationEnabled {
                items.append(
                    (
                        "Abonelik ve Aylık Kullanım",
                        "Ödeme işlemleri Apple App Store (StoreKit 2) güvencesiyle yapılır. Aylık ücretsiz hak sayacı yalnızca cihazınızın güvenli Keychain alanında tutulur."
                    )
                )
            }
            return items
        case .terms:
            var items: [(heading: String, body: String)] = [
                (
                    "Kullanım Amacı",
                    "DurakAlarm toplu taşıma yolculuklarında varış noktanıza yaklaştığınızda sizi uyandırmak için geliştirilmiştir. GPS sinyali tünel, metro veya düşük pil modunda kesintiye uğrayabileceğinden kritik durumlarda ek önlem almanız önerilir."
                )
            ]
            if SubscriptionManager.isMonetizationEnabled {
                items.append(
                    (
                        "Abonelik Yenileme",
                        "Aylık ve Yıllık Pro abonelikleri, dönem bitiminden en az 24 saat önce iptal edilmediği sürece Apple ID hesabınız üzerinden otomatik yenilenir. Aboneliklerinizi iPhone Ayarlar > Apple Hesabı > Abonelikler bölümünden yönetebilirsiniz."
                    )
                )
            }
            return items
        }
    }
}

/// In-app Privacy Policy and Terms of Use sheet.
struct LegalInfoView: View {
    let document: LegalDocumentType
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(document.sections, id: \.heading) { section in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(section.heading)
                                .font(.headline)
                            Text(section.body)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                    }

                    if SubscriptionManager.isMonetizationEnabled && document == .terms,
                       let eulaURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/") {
                        Link(destination: eulaURL) {
                            HStack {
                                Label("Apple Standart EULA'yı Görüntüle", systemImage: "safari")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(.indigo)
                            .padding(16)
                            .frame(maxWidth: .infinity)
                            .background(
                                Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                            )
                        }
                    }
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(document.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kapat") {
                        dismiss()
                    }
                }
            }
        }
    }
}
