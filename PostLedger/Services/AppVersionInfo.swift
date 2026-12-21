import Foundation
import SwiftUI

enum AppVersionInfo {
    static let displayVersion = "v3.1.1(a)"
    static let buildBadgeText = "build14"
    static let versionString = "v3.1.1(a)[build14]"
    static let shortVersion = "3.1.1"
    static let buildNumber = "14"
    static let editionTitle = "iOS 3.1.1(a) Stable"
}

/// Displays the semantic version paired with a rounded-rectangle build badge (e.g. `v2.0.2` `[build9]`).
struct AppVersionBadgeView: View {
    var versionFont: Font = .body
    var badgeFont: Font = .caption.weight(.semibold).monospacedDigit()
    var badgeTint: Color = .secondary

    var body: some View {
        HStack(spacing: 6) {
            Text(AppVersionInfo.displayVersion)
                .font(versionFont)
                .foregroundStyle(.secondary)

            Text(AppVersionInfo.buildBadgeText)
                .font(badgeFont)
                .foregroundStyle(badgeTint)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(badgeTint.opacity(0.14))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(badgeTint.opacity(0.30), lineWidth: 0.75)
                )
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(AppVersionInfo.displayVersion) \(AppVersionInfo.buildBadgeText)")
    }
}
