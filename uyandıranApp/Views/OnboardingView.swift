import SwiftUI

/// First-launch 3-page onboarding experience introducing the transit alarm workflow and privacy guarantee.
struct OnboardingView: View {
    var onComplete: () -> Void

    @State private var currentPage = 0

    private var pages: [(icon: String, tint: Color, title: String, subtitle: String)] {
        let thirdPage: (icon: String, tint: Color, title: String, subtitle: String) = SubscriptionManager.isMonetizationEnabled
            ? (
                "alarm.waves.left.and.right.fill",
                .purple,
                "Ayda 1 Alarm Ücretsiz",
                "Tüm alarm sesleri ve açık/koyu tema herkese ücretsiz. Sınırsız alarm, favori duraklar ve çift çember ön uyarı için istediğin zaman Pro'ya geçebilirsin."
            )
            : (
                "alarm.waves.left.and.right.fill",
                .purple,
                "Favori Duraklar ve Ön Uyarı",
                "Sık kullandığın durakları favorilere ekle, çift çember ön uyarı ile durağına yaklaşmadan hazırlan ve istediğin alarm sesini seç."
            )

        return [
            (
                "tram.fill",
                .indigo,
                "Toplu Taşımada Rahatça Uyu",
                "Haritada inmek istediğin durağa dokun veya arayarak seç, çember yarıçapını ayarla. Çemberin içine girdiğinde alarm seni uyandırsın."
            ),
            (
                "lock.shield.fill",
                .blue,
                "Konumun Sadece Cihazında Kalır",
                "Uygulama hiçbir sunucuya bağlanmaz. Konum ve bildirim izinleri yalnızca varış mesafenizi hesaplamak ve ekran kilitliyken bile durağa gelince alarmı çalmak için kullanılır."
            ),
            thirdPage
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Geç") {
                    onComplete()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .padding(.top, 12)
            }

            TabView(selection: $currentPage) {
                ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
                    VStack(spacing: 26) {
                        Spacer()

                        ZStack {
                            Circle()
                                .fill(page.tint.opacity(0.14))
                                .frame(width: 140, height: 140)

                            Circle()
                                .fill(page.tint.opacity(0.22))
                                .frame(width: 104, height: 104)

                            Image(systemName: page.icon)
                                .font(.system(size: 46, weight: .bold))
                                .foregroundStyle(page.tint)
                        }

                        VStack(spacing: 12) {
                            Text(page.title)
                                .font(.title2.weight(.bold))
                                .multilineTextAlignment(.center)

                            Text(page.subtitle)
                                .font(.body)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 24)
                        }

                        Spacer()
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button {
                if currentPage < pages.count - 1 {
                    withAnimation(.snappy) {
                        currentPage += 1
                    }
                } else {
                    onComplete()
                }
            } label: {
                Text(currentPage < pages.count - 1 ? "Devam Et" : "Başla")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: 420)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity)
                    .background(
                        LinearGradient(
                            colors: [.indigo, .blue],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                    )
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
        }
        .background(Color(.systemBackground))
    }
}
