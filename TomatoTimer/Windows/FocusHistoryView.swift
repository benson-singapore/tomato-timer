import SwiftUI

struct FocusHistoryView: View {
    let stats: StatsService
    let timer: TimerEngine

    @Environment(\.colorScheme) private var scheme
    @State private var range: FocusHistoryRange = .last30Days
    @State private var tag = ""
    @State private var appliedTag = ""
    @State private var queryDate = Date()
    @State private var offset = 0
    @State private var page = FocusHistoryPage(rows: [], hasMore: false)
    @State private var readingFailed = false

    private var palette: WindowPalette { WindowPalette(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("专注记录")
                .font(.system(size: 25, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            filters
            results
        }
        .padding(26)
        .foregroundStyle(palette.ink)
        .task { search() }
        .onChange(of: range) { _, _ in search() }
        .onChange(of: timer.completedFocusCount) { _, _ in search(using: appliedTag) }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in search(using: appliedTag) }
    }

    private var filters: some View {
        HStack(spacing: 10) {
            Picker("完成日期", selection: $range) {
                ForEach(FocusHistoryRange.allCases, id: \.self) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .fixedSize()
            Spacer()
            TextField("搜索任务标签", text: $tag)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 115, idealWidth: 190, maxWidth: 230)
                .onSubmit { search() }
            Button("查询") { search() }
            if !tag.isEmpty || !appliedTag.isEmpty {
                Button("清除") {
                    tag = ""
                    search()
                }
            }
        }
        .controlSize(.regular)
    }

    @ViewBuilder
    private var results: some View {
        if readingFailed {
            emptyState("无法读取专注记录", icon: "exclamationmark.circle") {
                Button("重试") { fetch(offset, matching: appliedTag, asOf: queryDate) }
            }
        } else if page.rows.isEmpty {
            emptyState("没有符合条件的记录", icon: "clock.arrow.circlepath") {
                if !appliedTag.isEmpty {
                    Button("清除标签筛选") {
                        tag = ""
                        search()
                    }
                }
            }
        } else {
            Table(page.rows) {
                TableColumn("完成时间") { row in
                    Text(row.end.formatted(.dateTime.year().month().day().hour().minute()))
                        .monospacedDigit()
                }
                .width(min: 135, ideal: 185)
                TableColumn("专注时长") { row in
                    Text(Duration.seconds(row.duration).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated)))
                        .monospacedDigit()
                }
                .width(min: 78, ideal: 100)
                TableColumn("任务标签") { row in
                    Text(row.tag ?? "未标记").lineLimit(1).help(row.tag ?? "未标记")
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8).strokeBorder(palette.line).allowsHitTesting(false)
            }

            HStack {
                Text("第 \(offset / FocusHistoryPage.size + 1) 页").foregroundStyle(palette.muted)
                Spacer()
                Button("上一页") {
                    fetch(offset - FocusHistoryPage.size, matching: appliedTag, asOf: queryDate)
                }
                .disabled(offset == 0)
                Button("下一页") {
                    fetch(offset + FocusHistoryPage.size, matching: appliedTag, asOf: queryDate)
                }
                .disabled(!page.hasMore)
            }
            .font(.system(size: 12))
        }
    }

    private func emptyState<Actions: View>(
        _ title: String, icon: String, @ViewBuilder actions: () -> Actions
    ) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 27))
                .foregroundStyle(palette.accent)
                .accessibilityHidden(true)
            Text(title).font(.system(size: 14, weight: .medium))
            actions()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.field.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }

    private func search(using filter: String? = nil) {
        appliedTag = (filter ?? tag).trimmingCharacters(in: .whitespacesAndNewlines)
        queryDate = Date()
        offset = 0
        fetch(0, matching: appliedTag, asOf: queryDate)
    }

    private func fetch(_ newOffset: Int, matching tag: String, asOf date: Date) {
        do {
            page = try stats.history(range: range, matching: tag, offset: newOffset, asOf: date)
            offset = newOffset
            readingFailed = false
        } catch {
            readingFailed = true
        }
    }
}
