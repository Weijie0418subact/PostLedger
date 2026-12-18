import SwiftUI

/// Animated launch screen that starts from the emerald-teal AppIcon backdrop,
/// animates the wallet pouch, card, receipt, and coin pieces into place,
/// and cross-fades into the complete App Logo with the app name and version at the bottom.
struct LaunchSplashView: View {
    var onFinished: (() -> Void)? = nil

    @State private var stage: Int = 0

    private let logoSize: CGFloat = 136
    private let cornerRadius: CGFloat = 30

    var body: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Spacer()

                ZStack {
                    // Base green logo backdrop (always visible first)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: "#157F63"), Color(hex: "#0B4D3B")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: logoSize, height: logoSize)
                        .shadow(color: Color(hex: "#0B4D3B").opacity(0.28), radius: 18, y: 8)

                    // Animated wallet pieces assembling inside the green logo square
                    ZStack {
                        // 1. Frosted mint inner pocket
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.24))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Color.white.opacity(0.35), lineWidth: 1)
                            )
                            .frame(width: 78, height: 48)
                            .offset(y: stage >= 1 ? -6 : 16)
                            .opacity(stage >= 1 ? 1 : 0)

                        // 2a. Emerald bank card peeking on left
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: "#1CA37E"), Color(hex: "#0E624C")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 38, height: 32)
                            .offset(x: -14, y: stage >= 2 ? -22 : 12)
                            .opacity(stage >= 2 ? 1 : 0)

                        // 2b. Crisp white receipt tab peeking on right
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.white)
                            .frame(width: 18, height: 28)
                            .offset(x: 18, y: stage >= 2 ? -20 : 12)
                            .opacity(stage >= 2 ? 1 : 0)

                        // 3a. Ivory-white folded pouch body
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.white, Color(white: 0.94)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 82, height: 52)
                            .offset(y: 12)
                            .scaleEffect(stage >= 3 ? 1 : 0.72)
                            .opacity(stage >= 3 ? 1 : 0)

                        // 3b. Frosted clasp strap + amber-gold coin
                        ZStack {
                            Capsule(style: .continuous)
                                .fill(Color(hex: "#D6EFE7").opacity(0.88))
                                .frame(width: 30, height: 18)
                                .offset(x: 26, y: 12)

                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [Color(hex: "#FBBF24"), Color(hex: "#D97706")],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 13, height: 13)
                                .offset(x: 20, y: 12)
                        }
                        .scaleEffect(stage >= 3 ? 1 : 0.5)
                        .opacity(stage >= 3 ? 1 : 0)
                    }
                    .frame(width: logoSize, height: logoSize)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .opacity(stage >= 4 ? 0 : 1)

                    // 4. Final crisp complete App Logo cross-fade
                    Image("LaunchLogo")
                        .resizable()
                        .scaledToFill()
                        .frame(width: logoSize, height: logoSize)
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                        .opacity(stage >= 4 ? 1 : 0)
                        .scaleEffect(stage >= 4 ? 1 : 0.96)
                }

                VStack(spacing: 6) {
                    Text("郵袋記帳")
                        .font(.title2.bold())
                        .foregroundStyle(.primary)

                    Text("PostLedger")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .tracking(1.2)
                }
                .opacity(stage >= 2 ? 1 : 0)
                .offset(y: stage >= 2 ? 0 : 8)

                Spacer()

                AppVersionBadgeView(
                    versionFont: .caption2.monospaced(),
                    badgeFont: .caption2.weight(.semibold).monospaced(),
                    badgeTint: .secondary
                )
                .padding(.bottom, 24)
            }
        }
        .task {
            await runSequence()
        }
    }

    @MainActor
    private func runSequence() async {
        stage = 0
        try? await Task.sleep(for: .milliseconds(120))
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
            stage = 1
        }
        try? await Task.sleep(for: .milliseconds(220))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.78)) {
            stage = 2
        }
        try? await Task.sleep(for: .milliseconds(240))
        withAnimation(.spring(response: 0.44, dampingFraction: 0.74)) {
            stage = 3
        }
        try? await Task.sleep(for: .milliseconds(320))
        withAnimation(.easeInOut(duration: 0.35)) {
            stage = 4
        }
        try? await Task.sleep(for: .milliseconds(450))
        onFinished?()
    }
}
