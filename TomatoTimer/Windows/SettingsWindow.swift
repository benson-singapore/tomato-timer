import AppKit
import SwiftUI
import UserNotifications

struct SettingsWindow: View {
    @Bindable var settings: Settings
    let alertSounds: AlertSoundService
    let updateChecker: UpdateChecker
    @Environment(\.colorScheme) private var scheme
    @State private var notificationStatus: UNAuthorizationStatus?
    @State private var previewedPhase: TimerPhase?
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
                Text("设置")
                    .font(.system(size: 25, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                section("计时") {
                    row("专注") { minuteField("专注", $settings.focusMinutes) }
                    row("短休息") { minuteField("短休息", $settings.shortBreakMinutes) }
                    row("长休息") { minuteField("长休息", $settings.longBreakMinutes) }
                    row("每隔几次专注进入长休息") { minuteField("长休息间隔", $settings.longBreakInterval, unit: "次") }
                    row("自动开始下一轮") { switchControl("自动开始下一轮", $settings.autoAdvance) }
                }
                section("提醒") {
                    row("到点播放提示音") { switchControl("到点播放提示音", $settings.soundEnabled) }
                    Group {
                        soundRow("专注结束", phase: .focus, selection: $settings.focusAlertSoundID,
                                 fallback: AlertSound.defaultFocusID)
                        soundRow("休息结束", phase: .shortBreak, selection: $settings.breakAlertSoundID,
                                 fallback: AlertSound.defaultBreakID)
                        row("提示音量") { alertVolumeControl }
                        row("响铃次数") {
                            Picker("响铃次数", selection: $settings.alertRepeat) {
                                ForEach(AlertRepeat.allCases, id: \.self) { repeatSetting in
                                    Text(repeatSetting.displayName).tag(repeatSetting)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 112)
                        }
                        row("最长响铃") {
                            Picker("最长响铃", selection: $settings.alertRingLimit) {
                                ForEach(AlertRingLimit.allCases) { limit in
                                    Text(limit.displayName).tag(limit)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 112)
                            .disabled(settings.alertRepeat != .continuous)
                        }
                    }
                    .disabled(!settings.soundEnabled)
                    row("系统通知") { notificationControl }
                    Text("提示音由应用播放，不受系统勿扰／专注模式影响。")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.muted)
                        .padding(.top, 4)
                }
                section("桌面番茄") {
                    row("始终置顶") { switchControl("始终置顶", $settings.alwaysOnTop) }
                    row("不透明度") { opacityControl }
                    row("刘海计时提示") { switchControl("刘海计时提示", $settings.showNotchActivity) }
                    row("刘海底部加高") { notchHeightControl }
                }
                aboutSection
            }
            .frame(maxWidth: 710)
            .padding(26)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.panel)
        .foregroundStyle(palette.ink)
        .tint(palette.toggle)
        .task { await readAuthorization() }
        .onDisappear {
            if alertSounds.previewingSoundID != nil { alertSounds.stop() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await readAuthorization() }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.field.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
    }

    private var aboutSection: some View {
        section("关于") {
            row("当前版本") {
                Text(updateChecker.currentVersion.versionAndBuild)
                    .font(.system(size: 13, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            row("项目仓库") {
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
            row("自动检查更新") {
                switchControl("自动检查更新", $settings.autoCheckUpdates)
            }
            row("软件更新") {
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

    private func row<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(palette.line).frame(height: 1)
            HStack {
                Text(label).font(.system(size: 13))
                Spacer()
                content()
            }
            .frame(minHeight: 36)
        }
    }

    private func minuteField(_ label: String, _ value: Binding<Int>, unit: String = "分钟") -> some View {
        PositiveNumberField(label: label, value: value, unit: unit, palette: palette)
    }

    private func switchControl(_ label: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(label, isOn: isOn).toggleStyle(TomatoSwitchStyle(onColor: palette.toggle))
    }

    private func soundRow(
        _ title: String, phase: TimerPhase, selection: Binding<AlertSound.ID>, fallback: AlertSound.ID
    ) -> some View {
        let sound = alertSounds.sounds.first { $0.id == selection.wrappedValue }
            ?? alertSounds.sounds.first { $0.id == fallback }
        let isPreviewing = sound.map { previewedPhase == phase && alertSounds.previewingSoundID == $0.id } ?? false
        let displayedSelection = Binding(
            get: { sound?.id ?? selection.wrappedValue },
            set: { id in
                if isPreviewing { alertSounds.stop() }
                selection.wrappedValue = id
            }
        )
        return row(title) {
            Picker("\(title)提示音", selection: displayedSelection) {
                ForEach([AlertSound.Source.bundled, .system], id: \.self) { source in
                    Section(source == .bundled ? "应用自带" : "系统提示音") {
                        ForEach(alertSounds.sounds.filter { $0.source == source }) { option in
                            Text(option.displayName).tag(option.id)
                        }
                    }
                }
            }
            .labelsHidden()
            .frame(width: 142)
            .disabled(alertSounds.sounds.isEmpty)

            Button {
                guard let sound else { return }
                if isPreviewing {
                    alertSounds.stop()
                } else {
                    if alertSounds.previewingSoundID != nil { alertSounds.stop() }
                    previewedPhase = phase
                    alertSounds.play(sound: sound)
                }
            } label: {
                Label(isPreviewing ? "停止" : "试听", systemImage: isPreviewing ? "stop.fill" : "play")
                    .frame(minWidth: 54)
            }
            .accessibilityLabel("\(isPreviewing ? "停止试听" : "试听")\(title)提示音")
            .disabled(sound == nil || alertSounds.isRinging)
        }
    }

    private var alertVolumeControl: some View {
        HStack(spacing: 10) {
            Slider(value: Binding(get: { Double(settings.alertVolumePercent) },
                                  set: { settings.alertVolumePercent = Int($0.rounded()) }),
                   in: 0...100, step: 1) {
                Text("提示音量")
            }
            .labelsHidden()
            .frame(width: 132)
            .accessibilityValue("\(settings.alertVolumePercent)%")
            Text("\(settings.alertVolumePercent)%")
                .monospacedDigit()
                .foregroundStyle(palette.muted)
                .frame(width: 36, alignment: .trailing)
                .accessibilityHidden(true)
        }
        .font(.system(size: 12))
    }

    private var notificationControl: some View {
        HStack(spacing: 8) {
            let isAllowed = notificationStatus == .authorized || notificationStatus == .provisional
            Text(isAllowed ? "已允许" : notificationStatus == nil ? "正在读取…" : "未允许")
                .foregroundStyle(palette.muted)
            if notificationStatus != nil && !isAllowed {
                Button("打开通知设置") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .controlSize(.small)
            }
        }
        .font(.system(size: 12))
    }

    private var opacityControl: some View {
        let percentage = TomatoOpacity.percentage(for: settings.opacity)
        return HStack(spacing: 10) {
            Text("\(percentage)%").monospacedDigit().foregroundStyle(palette.muted)
            Slider(
                value: Binding(get: { Double(percentage) }, set: { settings.opacity = $0 / 100 }),
                in: 70...100, step: 10
            ) { Text("不透明度") }
            .labelsHidden()
            .frame(width: 90)
            .accessibilityValue("\(percentage)%")
        }
        .font(.system(size: 12))
    }

    private func readAuthorization() async {
        notificationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private var notchHeightControl: some View {
        Stepper(value: $settings.notchHeightExtension, in: Settings.notchHeightExtensionRange) {
            Text("\(settings.notchHeightExtension) 点")
                .monospacedDigit()
                .foregroundStyle(palette.muted)
                .accessibilityLabel("刘海底部加高 \(settings.notchHeightExtension) 点")
        }
        .font(.system(size: 12))
        .controlSize(.small)
    }
}

private struct TomatoSwitchStyle: ToggleStyle {
    let onColor: Color
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            Capsule()
                .fill(configuration.isOn ? onColor : Color(white: 0.47))
                .frame(width: 29, height: 17)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle().fill(.white).frame(width: 13, height: 13).padding(.horizontal, 2)
                }
                .frame(height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}

private struct PositiveNumberField: View {
    let label: String
    @Binding var value: Int
    let unit: String
    let palette: WindowPalette
    @State private var text = ""
    @FocusState private var focused: Bool

    private var parsed: Int? {
        guard let number = Int(text.trimmingCharacters(in: .whitespaces)), number > 0 else { return nil }
        return number
    }

    var body: some View {
        HStack(spacing: 5) {
            if focused && parsed == nil {
                Text("请输入大于 0 的整数").foregroundStyle(palette.accent)
            }
            TextField(label, text: $text)
                .labelsHidden()
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .focused($focused)
                .frame(width: 35, height: 22)
                .padding(.horizontal, 4)
                .background(palette.field, in: RoundedRectangle(cornerRadius: 5))
            Text(unit).foregroundStyle(palette.muted)
            Stepper(label, onIncrement: { change(1) }, onDecrement: { change(-1) })
                .labelsHidden()
                .controlSize(.small)
        }
        .font(.system(size: 12))
        .onAppear { text = String(value) }
        .onChange(of: text) { _, _ in
            if let parsed, parsed != value { value = parsed }
        }
        .onChange(of: value) { _, next in
            if !focused { text = String(next) }
        }
        .onChange(of: focused) { _, editing in
            if !editing { text = String(value) }
        }
        .onSubmit {
            if parsed != nil { focused = false }
        }
    }

    private func change(_ adjustment: Int) {
        if adjustment > 0 && value == Int.max { return }
        value = max(1, value + adjustment)
        text = String(value)
    }
}
