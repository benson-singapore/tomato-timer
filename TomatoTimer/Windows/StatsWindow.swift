import AppKit
import Charts
import SwiftUI

struct StatsWindow: View {
    let stats: StatsService
    let timer: TimerEngine

    @Environment(\.colorScheme) private var scheme
    @State private var period: StatsPeriod = .week
    @State private var breakdown = FocusBreakdown()
    @State private var streak = 0
    @State private var readingFailed = false
    @State private var selectedBar: Int?
    @FocusState private var chartFocused: Bool

    private var palette: WindowPalette { WindowPalette(scheme) }
    private var calendar: Calendar { .autoupdatingCurrent }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("专注统计")
                    .font(.system(size: 25, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                periodPicker
            }
            if readingFailed {
                VStack(spacing: 10) {
                    Text("无法读取统计").foregroundStyle(palette.muted)
                    Button("重试", action: reload)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                metrics
                if breakdown.totals.count == 0 {
                    Text("还没有完成的番茄")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.muted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(palette.field.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                } else {
                    chart
                        .padding(16)
                        .background(palette.field.opacity(0.42), in: RoundedRectangle(cornerRadius: 10))
                    tagTable
                }
            }
        }
        .padding(26)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.panel)
        .foregroundStyle(palette.ink)
        .task { reload() }
        .onChange(of: period) { _, _ in reload() }
        .onChange(of: timer.completedFocusCount) { _, _ in reload() }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in reload() }
    }

    private var periodPicker: some View {
        HStack(spacing: 2) {
            periodButton("今天", .today)
            periodButton("本周", .week)
            periodButton("本月", .month)
        }
        .padding(3)
        .background(palette.field, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("统计周期")
    }

    private func periodButton(_ title: String, _ option: StatsPeriod) -> some View {
        Button {
            period = option
        } label: {
            Text(title)
                .font(.system(size: 12, weight: period == option ? .semibold : .regular))
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(period == option ? palette.panel : .clear, in: RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(period == option ? .isSelected : [])
    }

    private var metrics: some View {
        HStack(alignment: .top, spacing: 12) {
            metric("专注时长", formatDuration(breakdown.totals.duration))
            metric("完成番茄", "\(breakdown.totals.count)")
            metric("连续专注", "\(streak) 天")
        }
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 12)).foregroundStyle(palette.muted)
            Text(value)
                .font(.system(size: 25, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(palette.field.opacity(0.68), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }

    private var chart: some View {
        VStack(alignment: .leading, spacing: 4) {
            Chart {
                ForEach(breakdown.buckets.indices, id: \.self) { index in
                    let bucket = breakdown.buckets[index]
                    BarMark(
                        x: .value("时段", String(index)),
                        y: .value("分钟", bucket.totals.duration / 60),
                        width: .ratio(0.66)
                    )
                        .foregroundStyle(palette.accent.opacity(selectedBar == nil || selectedBar == index ? 1 : 0.55))
                        .cornerRadius(4)
                        .accessibilityLabel(bucketLabel(bucket))
                        .accessibilityValue("\(formatDuration(bucket.totals.duration))，\(bucket.totals.count) 个番茄")
                }
            }
            .chartXScale(domain: breakdown.buckets.indices.map { String($0) })
            .chartYScale(domain: 0...chartMaximum)
            .chartXAxis {
                AxisMarks(values: axisIndices.map { String($0) }) { value in
                    if let index = value.as(String.self).flatMap(Int.init), breakdown.buckets.indices.contains(index) {
                        AxisValueLabel(centered: true) {
                            Text(axisLabel(breakdown.buckets[index])).foregroundStyle(palette.muted)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .stride(by: gridStep)) { value in
                    AxisGridLine().foregroundStyle(palette.line)
                    if let minutes = value.as(Double.self) {
                        AxisValueLabel { Text(minutes.formatted(.number.precision(.fractionLength(0)))).foregroundStyle(palette.muted) }
                    }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let point):
                                if let plot = proxy.plotFrame, geometry[plot].contains(point),
                                   let value: String = proxy.value(atX: point.x - geometry[plot].origin.x),
                                   let index = Int(value) {
                                    select(index)
                                } else { selectedBar = nil }
                            case .ended:
                                if !chartFocused { selectedBar = nil }
                            }
                        }
                }
            }
            .focusable()
            .focused($chartFocused)
            .onChange(of: chartFocused) { _, focused in
                if focused && selectedBar == nil { select(0) }
            }
            .onKeyPress(.leftArrow) { select((selectedBar ?? 0) - 1); return .handled }
            .onKeyPress(.rightArrow) { select((selectedBar ?? -1) + 1); return .handled }
            .accessibilityLabel(period == .today ? "每小时专注时长" : "每日专注时长")
            .frame(minHeight: 100, maxHeight: .infinity)

            if let selectedBar, breakdown.buckets.indices.contains(selectedBar) {
                let bucket = breakdown.buckets[selectedBar]
                Text("\(bucketLabel(bucket)) · \(formatDuration(bucket.totals.duration)) · \(bucket.totals.count) 个番茄")
                    .accessibilityAddTraits(.updatesFrequently)
            } else {
                Text(period == .today ? "每小时专注时长 · 分钟" : "每日专注时长 · 分钟")
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(palette.muted)
    }

    private var gridStep: Double {
        let maximum = (breakdown.buckets.map { $0.totals.duration }.max() ?? 0) / 60
        let roughStep = max(5, maximum / 3)
        let magnitude = pow(10, floor(log10(roughStep)))
        return ([1, 2, 2.5, 5, 10].map { $0 * magnitude }.first { $0 >= roughStep }) ?? roughStep
    }

    private var chartMaximum: Double {
        let maximum = (breakdown.buckets.map { $0.totals.duration }.max() ?? 0) / 60
        return max(gridStep * 2, gridStep * ceil(maximum / gridStep))
    }

    private var axisIndices: [Int] {
        let count = breakdown.buckets.count
        switch period {
        case .today: return breakdown.buckets.indices.filter { $0.isMultiple(of: 4) }
        case .week: return Array(breakdown.buckets.indices)
        case .month: return [0, 7, 14, 21, count - 1].filter { breakdown.buckets.indices.contains($0) }
        }
    }

    private func axisLabel(_ bucket: FocusBucket) -> String {
        switch period {
        case .today: return "\(calendar.component(.hour, from: bucket.start)):00"
        case .week: return bucket.start.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "zh_CN")))
        case .month: return "\(calendar.component(.day, from: bucket.start))"
        }
    }

    private func bucketLabel(_ bucket: FocusBucket) -> String {
        let components = calendar.dateComponents([.month, .day, .hour], from: bucket.start)
        let day = "\(components.month ?? 0)月\(components.day ?? 0)日"
        return period == .today ? "\(day) \(components.hour ?? 0):00" : day
    }

    private var tagTable: some View {
        VStack(spacing: 0) {
            tableRow("任务标签", "专注时长").foregroundStyle(palette.muted)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(breakdown.tags) { entry in
                        tableRow(entry.tag ?? "未标记", formatDuration(entry.totals.duration))
                    }
                }
            }
            .frame(height: CGFloat(min(3, breakdown.tags.count)) * 26)
        }
        .font(.system(size: 12))
    }

    private func tableRow(_ title: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(palette.line).frame(height: 1)
            HStack {
                Text(title).lineLimit(1)
                Spacer()
                Text(value).monospacedDigit()
            }
            .frame(height: 25)
        }
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        return minutes < 60 ? "\(minutes) 分" : "\(minutes / 60) 小时 \(minutes % 60) 分"
    }

    private func select(_ index: Int) {
        guard !breakdown.buckets.isEmpty else { return }
        selectedBar = min(max(0, index), breakdown.buckets.count - 1)
    }

    private func reload() {
        do {
            let now = Date()
            breakdown = try stats.breakdown(for: period, asOf: now)
            streak = try stats.streak(asOf: now)
            selectedBar = nil
            readingFailed = false
        } catch {
            readingFailed = true
        }
    }
}
