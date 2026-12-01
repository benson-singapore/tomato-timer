import SwiftUI

struct UpdateReleaseLink: View {
    let release: UpdateRelease
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = WindowPalette(scheme)
        Button(action: action) {
            HStack(spacing: 6) {
                Circle()
                    .fill(palette.updateDot)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
                Text("新版本 v\(release.version)")
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 24, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .font(.system(size: 12))
        .foregroundStyle(palette.updateLink)
        .accessibilityLabel("新版本 v\(release.version)，在浏览器中查看")
        .onKeyPress(.return) {
            action()
            return .handled
        }
    }
}
