import SwiftUI

/// High-contrast full-screen wake-up overlay displayed when the user enters the destination circle.
struct AlarmRingingView: View {
    let target: AlarmTarget?
    let remainingDistance: Double?
    let onStop: () -> Void

    @State private var animateRings = false
    @State private var shakeBell = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.14, green: 0.08, blue: 0.30),
                    Color(red: 0.58, green: 0.09, blue: 0.18)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 32) {
                Spacer()

                ZStack {
                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .stroke(.white.opacity(animateRings ? 0.0 : 0.35), lineWidth: 2.5)
                            .frame(width: 120, height: 120)
                            .scaleEffect(animateRings ? 2.4 : 1.0)
                            .animation(
                                .easeOut(duration: 1.8)
                                .repeatForever(autoreverses: false)
                                .delay(Double(index) * 0.55),
                                value: animateRings
                            )
                    }

                    Circle()
                        .fill(.white.opacity(0.18))
                        .frame(width: 124, height: 124)

                    Image(systemName: "bell.and.waves.left.and.right.fill")
                        .font(.system(size: 52, weight: .bold))
                        .foregroundStyle(.white)
                        .rotationEffect(.degrees(shakeBell ? 10 : -10))
                        .animation(
                            .easeInOut(duration: 0.14).repeatForever(autoreverses: true),
                            value: shakeBell
                        )
                }
                .frame(height: 220)

                VStack(spacing: 12) {
                    Text("Durağınıza Yaklaştınız!")
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    if let target {
                        Text(target.title)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.92))
                            .multilineTextAlignment(.center)
                    }

                    if let remainingDistance {
                        Text("Merkeze uzaklık: \(DistanceFormatter.format(remainingDistance))")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.78))
                    }
                }
                .padding(.horizontal, 24)

                Spacer()

                Button(action: onStop) {
                    HStack(spacing: 12) {
                        Image(systemName: "stop.circle.fill")
                            .font(.title2)
                        Text("Alarmı Durdur")
                            .font(.title3.weight(.bold))
                    }
                    .foregroundStyle(Color(red: 0.58, green: 0.09, blue: 0.18))
                    .frame(maxWidth: 420)
                    .frame(height: 66)
                    .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 24)
                .padding(.bottom, 36)
            }
        }
        .onAppear {
            animateRings = true
            shakeBell = true
        }
    }
}
