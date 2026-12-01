import SwiftUI

enum ManagementSection: String, CaseIterable, Identifiable {
    case stats = "专注统计"
    case history = "专注记录"
    case settings = "设置"
    case about = "关于"

    var id: Self { self }
    var symbol: String {
        switch self {
        case .stats: "chart.bar.xaxis"
        case .history: "clock.arrow.circlepath"
        case .settings: "slider.horizontal.3"
        case .about: "info.circle"
        }
    }
}

@MainActor
@Observable
final class ManagementNavigation {
    var section: ManagementSection = .stats
}

struct ManagementWindow: View {
    static let initialSize = CGSize(width: 1_000, height: 680)
    static let minimumSize = CGSize(width: 740, height: 520)

    let navigation: ManagementNavigation
    let settings: Settings
    let timer: TimerEngine
    let stats: StatsService
    let alertSounds: AlertSoundService
    let updateChecker: UpdateChecker

    @Environment(\.colorScheme) private var scheme
    private var palette: WindowPalette { WindowPalette(scheme) }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider().overlay(palette.line)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(palette.panel)
        }
        .frame(
            minWidth: Self.minimumSize.width, idealWidth: Self.initialSize.width, maxWidth: .infinity,
            minHeight: Self.minimumSize.height, idealHeight: Self.initialSize.height, maxHeight: .infinity
        )
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9).fill(palette.accent.opacity(0.13))
                    Image("fruit-focus").resizable().aspectRatio(contentMode: .fit)
                    Image("calyx").resizable().aspectRatio(contentMode: .fit)
                }
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
                Text("番茄时钟").font(.system(size: 15, weight: .semibold))
            }
            .padding(.bottom, 19)

            ForEach(ManagementSection.allCases) { item in
                Button {
                    navigation.section = item
                } label: {
                    HStack {
                        Label(item.rawValue, systemImage: item.symbol)
                        if item == .about && updateChecker.hasUpdate {
                            Spacer()
                            updateDot
                        }
                    }
                    .font(.system(size: 13, weight: navigation.section == item ? .semibold : .regular))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 10)
                    .foregroundStyle(navigation.section == item ? palette.accent : palette.ink)
                    .background {
                        if navigation.section == item {
                            RoundedRectangle(cornerRadius: 8).fill(palette.accent.opacity(0.12))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(item == .about && updateChecker.hasUpdate ? "有新版本" : "")
                .accessibilityAddTraits(navigation.section == item ? .isSelected : [])
            }
            Spacer(minLength: 14)
            versionFooter
        }
        .padding(.horizontal, 14)
        .padding(.top, 24)
        .padding(.bottom, 14)
        .frame(width: 184)
        .frame(maxHeight: .infinity)
        .background(palette.field)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("管理导航")
    }

    private var versionFooter: some View {
        VStack(alignment: .leading, spacing: 4) {
            Rectangle().fill(palette.line).frame(height: 1)
                .accessibilityHidden(true)
                .padding(.bottom, 9)
            Button {
                navigation.section = .about
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(updateChecker.currentVersion.displayText)
                        .foregroundStyle(palette.muted)
                    if updateChecker.hasUpdate, let release = updateChecker.latestRelease {
                        HStack(spacing: 6) {
                            updateDot
                            Text("新版本 v\(release.version)")
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(palette.updateLink)
                    }
                }
                .font(.system(size: 12))
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 24, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("打开关于页面")
        }
    }

    private var updateDot: some View {
        Circle()
            .fill(palette.updateDot)
            .frame(width: 7, height: 7)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        switch navigation.section {
        case .stats:
            StatsWindow(stats: stats, timer: timer)
        case .history:
            FocusHistoryView(stats: stats, timer: timer)
        case .settings:
            SettingsWindow(settings: settings, alertSounds: alertSounds)
        case .about:
            AboutWindow(settings: settings, updateChecker: updateChecker)
        }
    }
}
