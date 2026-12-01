import Foundation

struct AlertSound: Identifiable, Equatable {
    enum Source: String {
        case system, bundled
    }

    static let defaultFocusID = "bundled:alarm"
    static let defaultBreakID = "bundled:soft-chime"

    let id: String
    let displayName: String
    let source: Source
    let url: URL

    static func catalog(bundle: Bundle = .main) -> [Self] {
        let bundled: [(id: String, name: String)] = [
            ("alarm", "闹铃"),
            ("kitchen-ding", "厨房计时器"),
            ("soft-chime", "柔和提示"),
            ("birdsong", "鸟鸣")
        ]
        let resources = bundled.compactMap { item -> Self? in
            guard let url = bundle.url(forResource: item.id, withExtension: "wav", subdirectory: "Sounds") else {
                return nil
            }
            return Self(id: "bundled:\(item.id)", displayName: item.name, source: .bundled, url: url)
        }
        let directory = URL(fileURLWithPath: "/System/Library/Sounds", isDirectory: true)
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isRegularFileKey], options: .skipsHiddenFiles
        )) ?? []
        let supportedExtensions = ["aif", "aiff", "caf", "m4a", "mp3", "wav"]
        let system = files.filter { url in
            supportedExtensions.contains(url.pathExtension.lowercased())
                && (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }.map { url in
            Self(id: "system:\(url.lastPathComponent)", displayName: url.deletingPathExtension().lastPathComponent,
                 source: .system, url: url)
        }.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
        return resources + system
    }
}

enum AlertRepeat: Hashable, CaseIterable, RawRepresentable {
    case times(Int)
    case continuous

    static let defaultValue: Self = .times(3)
    private static let repeatCounts = 1...5
    static let allCases = repeatCounts.map(Self.times) + [.continuous]

    init?(rawValue: Int) {
        if rawValue == 0 { self = .continuous }
        else if Self.repeatCounts.contains(rawValue) { self = .times(rawValue) }
        else { return nil }
    }

    var rawValue: Int {
        switch self {
        case .times(let count): count
        case .continuous: 0
        }
    }

    var displayName: String {
        switch self {
        case .times(let count): "\(count) 次"
        case .continuous: "持续"
        }
    }
}

enum AlertRingLimit: Int, CaseIterable, Identifiable {
    case thirtySeconds = 30
    case oneMinute = 60
    case threeMinutes = 180
    case fiveMinutes = 300

    var id: Int { rawValue }
    var displayName: String { rawValue < 60 ? "\(rawValue) 秒" : "\(rawValue / 60) 分钟" }
}
