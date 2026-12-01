import SwiftUI

struct AboutWindow: View {
    @Bindable var settings: Settings
    let updateChecker: UpdateChecker
    @Environment(\.colorScheme) private var scheme
    @State private var updateFeedback: UpdateFeedback?

    private enum UpdateFeedback {
        case upToDate
        case failed
        case ignored(String)
    }

    private var palette: WindowPalette { WindowPalette(scheme) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("关于")
                    .font(.system(size: 25, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                aboutSection
            }
            .frame(maxWidth: 710)
            .padding(26)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .tint(palette.toggle)
    }

    private var aboutSection: some View {
        SettingsCard("版本与更新") {
            SettingsRow("当前版本") {
                Text(updateChecker.currentVersion.versionAndBuild)
                    .font(.system(size: 13, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            SettingsRow("项目仓库") {
                Link(destination: UpdateChecker.repositoryURL) {
                    HStack(spacing: 5) {
                        Text("GitHub")
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 9, weight: .semibold))
                    }
                }
                .font(.system(size: 12))
                .foregroundStyle(palette.updateLink)
                .accessibilityLabel("在浏览器中打开 GitHub 仓库")
            }
            SettingsRow("自动检查更新") {
                Toggle("自动检查更新", isOn: $settings.autoCheckUpdates)
                    .toggleStyle(TomatoSwitchStyle(onColor: palette.toggle))
            }
            SettingsRow("软件更新") {
                Button(updateChecker.isChecking ? "检查中…" : "检查更新") {
                    Task { await checkForUpdates() }
                }
                .controlSize(.small)
                .disabled(updateChecker.isChecking)
            }
            if updateChecker.hasUpdate, let release = updateChecker.latestRelease {
                updateRow(release)
            }
            if !updateChecker.isChecking, let feedbackText {
                Text(feedbackText)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.muted)
                    .padding(.top, 4)
            }
        }
    }

    private func updateRow(_ release: UpdateRelease) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(palette.line).frame(height: 1)
                .accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack {
                    UpdateReleaseLink(release: release) { updateChecker.openReleasePage() }
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 12)
                    ignoreUpdateButton(release)
                }
                VStack(alignment: .leading, spacing: 4) {
                    UpdateReleaseLink(release: release) { updateChecker.openReleasePage() }
                    ignoreUpdateButton(release)
                }
                .padding(.vertical, 4)
            }
            .frame(minHeight: 36)
        }
    }

    private func ignoreUpdateButton(_ release: UpdateRelease) -> some View {
        Button("忽略此版本") {
            updateChecker.ignore(version: release.version)
            updateFeedback = .ignored(release.version)
        }
        .controlSize(.small)
    }

    private var feedbackText: String? {
        switch updateFeedback {
        case .failed: "暂时无法检查，请稍后重试"
        case .upToDate: updateChecker.hasNewerRelease ? nil : "已是最新版本"
        case .ignored(let version): updateChecker.hasUpdate ? nil : "已忽略 v\(version)"
        case nil: nil
        }
    }

    @MainActor
    private func checkForUpdates() async {
        guard !updateChecker.isChecking else { return }
        updateFeedback = nil
        if await updateChecker.checkNow() {
            if !updateChecker.hasNewerRelease {
                updateFeedback = .upToDate
            } else if !updateChecker.hasUpdate, let release = updateChecker.latestRelease {
                updateFeedback = .ignored(release.version)
            }
        } else {
            updateFeedback = .failed
        }
    }
}
