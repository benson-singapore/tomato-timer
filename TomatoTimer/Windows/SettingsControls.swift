import SwiftUI

struct SettingsCard<Content: View>: View {
    let title: String
    private let content: Content
    @Environment(\.colorScheme) private var scheme

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(WindowPalette(scheme).field.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct SettingsRow<Content: View>: View {
    let label: String
    private let content: Content
    @Environment(\.colorScheme) private var scheme

    init(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(WindowPalette(scheme).line).frame(height: 1)
            HStack {
                Text(label).font(.system(size: 13))
                Spacer()
                content
            }
            .frame(minHeight: 36)
        }
    }
}

struct TomatoSwitchStyle: ToggleStyle {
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
