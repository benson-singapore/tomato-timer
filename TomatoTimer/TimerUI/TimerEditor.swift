import SwiftUI

struct TimerEditor: View {
    let initialMinutes: Int
    let initialTag: String
    let showsTag: Bool
    let save: (Int, String?) -> Void
    let cancel: () -> Void
    @State private var minutes = ""
    @State private var tag = ""
    @State private var showsError = false
    @FocusState private var minuteFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TextField("时长", text: $minutes)
                    .textFieldStyle(.roundedBorder)
                    .focused($minuteFocused)
                Text("分钟")
            }
            if showsTag {
                TextField("任务标签（可选）", text: $tag)
                    .textFieldStyle(.roundedBorder)
            }
            if showsError {
                Text("请输入大于 0 的整分钟").font(.caption).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("取消", action: cancel).keyboardShortcut(.cancelAction)
                Button("确定", action: submit).keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 237)
        .onAppear {
            minutes = String(initialMinutes)
            tag = initialTag
            minuteFocused = true
        }
        .onSubmit(submit)
    }

    private func submit() {
        guard let value = Int(minutes.trimmingCharacters(in: .whitespaces)), value > 0 else {
            showsError = true
            minuteFocused = true
            return
        }
        let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        save(value, trimmed.isEmpty ? nil : trimmed)
    }
}
