import SwiftUI

struct TomatoFace: View {
    static let panelSize = CGSize(width: 176, height: 160)
    static func panelSize(for size: DesktopTomatoSize) -> CGSize {
        CGSize(width: panelSize.width * size.scale, height: panelSize.height * size.scale)
    }

    static let digitsHitBox = CGRect(x: 20, y: 56, width: 136, height: 36)
    static let actionHitBox = CGRect(x: 31, y: 89, width: 114, height: 24)
    private static let drawingSize = CGSize(width: 154, height: 140)
    private static let cream = Color(red: 1, green: 243 / 255, blue: 220 / 255)
    private static let pillColor = Color(red: 95 / 255, green: 47 / 255, blue: 40 / 255)

    let timer: TimerEngine
    let settings: Settings
    let presentation: TomatoPresentation
    let alertSounds: AlertSoundService
    let edit: () -> Void
    let act: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focus: FocusTarget?
    @State private var showHover = false

    private enum FocusTarget { case face, digits, action }

    var body: some View {
        let size = presentation.size
        let windowSize = Self.panelSize(for: size)
        ZStack {
            groundShadow
            ZStack {
                fruit
                leaves
                tickMarks
                digits
                status
            }
            .frame(width: Self.drawingSize.width, height: Self.drawingSize.height)
            .offset(y: presentation.dragging && !reduceMotion ? -5 : 0)
        }
        .frame(width: Self.panelSize.width, height: Self.panelSize.height)
        .scaleEffect(size.scale)
        .frame(width: windowSize.width, height: windowSize.height)
        .animation(liftAnimation, value: presentation.dragging)
        .onChange(of: presentation.hovering, initial: true) { _, hovered in
            withAnimation(reduceMotion ? nil : .easeOut(duration: hovered ? 0.12 : 0.16)) {
                showHover = hovered
            }
        }
        .focusable(interactions: .activate)
        .focused($focus, equals: .face)
        .focusEffectDisabled()
        .onKeyPress(.space) {
            if focus == .digits { edit() } else { act() }
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("番茄时钟")
        .accessibilityAction(named: Text(actionLabel), act)
    }

    private var liftAnimation: Animation? {
        reduceMotion ? nil : .easeOut(duration: presentation.dragging ? 0.10 : 0.16)
    }

    private var groundShadow: some View {
        Ellipse()
            .fill(Color(red: 37 / 255, green: 27 / 255, blue: 23 / 255))
            .frame(width: 100, height: 8)
            .opacity((presentation.dragging ? 0.21 : 0.33) * visualOpacity)
            .blur(radius: presentation.dragging ? 7 : 4)
            .position(x: 88, y: 145)
            .accessibilityHidden(true)
    }

    private var visualOpacity: Double { min(1, max(0.7, settings.opacity)) }
    private var phase: TimerPhase { presentation.completion?.phase ?? timer.phase }
    private var clock: String { presentation.completion == nil ? timer.clockText : "00:00" }

    private var fruit: some View {
        let name = phase == .focus ? "fruit-focus" : "fruit-rest"
        return artwork(name)
            .opacity(visualOpacity)
            .overlay {
                if visualOpacity < 1 {
                    artwork(name)
                        .mask {
                            RadialGradient(
                                stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 1)],
                                center: UnitPoint(x: 0.5, y: 0.47),
                                startRadius: 0, endRadius: 62
                            )
                        }
                }
            }
            .accessibilityHidden(true)
    }

    private var leaves: some View {
        let reduceMotion = reduceMotion
        return artwork("calyx")
            .opacity(visualOpacity)
            .keyframeAnimator(initialValue: 0.0, trigger: presentation.completionVersion) { content, angle in
                content.rotationEffect(
                    .degrees(reduceMotion ? 0 : angle),
                    anchor: UnitPoint(x: 0.5, y: 29 / 140)
                )
            } keyframes: { _ in
                LinearKeyframe(-6, duration: 0.12)
                LinearKeyframe(4, duration: 0.12)
                LinearKeyframe(-2, duration: 0.12)
                LinearKeyframe(0, duration: 0.12)
            }
            .accessibilityHidden(true)
    }

    private func artwork(_ name: String) -> some View {
        Image(name).resizable()
            .frame(width: Self.drawingSize.width, height: Self.drawingSize.height)
    }

    private var tickMarks: some View {
        let lit = presentation.completion == nil ? Int(ceil(25 * (1 - timer.progress))) : 0
        return Canvas { context, _ in
            for index in 0..<25 {
                let angle = (145 - Double(index) * 110 / 24) * .pi / 180
                let x = cos(angle)
                let y = sin(angle)
                var tick = Path()
                tick.move(to: CGPoint(x: 77 + 52 * x, y: 73 + 48 * y))
                tick.addLine(to: CGPoint(x: 77 + 56 * x, y: 73 + 52 * y))
                context.stroke(tick, with: .color(Self.cream.opacity(index < lit ? 1 : 0.22)),
                               style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }

    private var digits: some View {
        Group {
            if timer.state == .idle && presentation.completion == nil {
                Button(action: edit) { digitLabel }
                    .buttonStyle(.plain)
                    .focused($focus, equals: .digits)
                    .accessibilityLabel("修改时长")
                    .accessibilityValue(clock)
            } else {
                digitLabel.accessibilityLabel("剩余时间").accessibilityValue(clock)
            }
        }
        .position(x: 77, y: 64)
    }

    private var digitLabel: some View {
        Text(clock)
            .font(.system(size: 31, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .tracking(-1)
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .foregroundStyle(Self.cream)
            .shadow(color: Color(red: 116 / 255, green: 46 / 255, blue: 37 / 255), radius: 1, y: 1)
            .frame(width: 136, height: 36)
    }

    private var status: some View {
        ZStack {
            Text(statusLabel)
                .opacity(showsAction ? 0 : 1)
                .accessibilityLabel(timer.statusText)
                .accessibilityHidden(showsAction)
            Button(action: act) {
                HStack(spacing: 4) {
                    if alertSounds.isRinging { Image(systemName: "stop.fill").font(.system(size: 8)) }
                    Text(actionLabel)
                }
                    .padding(.horizontal, 9)
                    .frame(minWidth: alertSounds.isRinging ? 72 : 56, minHeight: 24)
                    .background(Self.pillColor, in: Capsule())
                    .overlay {
                        if focus == .face || focus == .action {
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focused($focus, equals: .action)
            .opacity(showsAction ? 1 : 0)
            .accessibilityLabel(actionLabel)
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(Self.cream)
        .position(x: 77, y: 89.5)
    }

    private var showsAction: Bool {
        alertSounds.isRinging || (showHover && !presentation.dragging) || focus == .face || focus == .action ||
            timer.state == .finished || presentation.completion != nil
    }

    private var statusLabel: String {
        timer.state == .paused ? "Ⅱ 已暂停" : timer.statusText
    }

    private var actionLabel: String {
        if alertSounds.isRinging { return "停止响铃" }
        if let completion = presentation.completion {
            return completion.nextPhase == .focus ? "开始专注" : "开始休息"
        }
        switch timer.state {
        case .running: return "Ⅱ 暂停"
        case .paused: return "▶ 继续"
        default: return timer.actionText
        }
    }
}
