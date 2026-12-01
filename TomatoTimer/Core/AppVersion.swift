import Foundation

struct AppVersion {
    let version: String
    let build: String

    init(bundle: Bundle = .main) {
        version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
    }

    init(version: String, build: String) {
        self.version = version
        self.build = build
    }

    var versionAndBuild: String { "\(version) (\(build))" }
    var displayText: String { "版本 \(versionAndBuild)" }
}

struct StableVersion: Comparable {
    private let components: [Substring]

    init?(tag: String) {
        let unprefixed = tag.hasPrefix("v") ? tag.dropFirst() : tag[...]
        let parts = unprefixed.split(separator: "+", omittingEmptySubsequences: false)
        guard parts.count == 1 || (parts.count == 2 && Self.isBuildMetadata(parts[1])) else { return nil }

        var components = parts[0].split(separator: ".", omittingEmptySubsequences: false)
        guard !components.isEmpty, components.allSatisfy({ part in
            !part.isEmpty && part.utf8.allSatisfy { (48...57).contains($0) }
        }) else { return nil }

        components = components.map { part in
            let stripped = part.drop(while: { $0 == "0" })
            return stripped.isEmpty ? "0" : stripped
        }
        while components.count > 1 && components.last == "0" { components.removeLast() }
        self.components = components
    }

    var normalized: String { components.joined(separator: ".") }

    static func < (lhs: Self, rhs: Self) -> Bool {
        for (left, right) in zip(lhs.components, rhs.components) {
            if left.count != right.count { return left.count < right.count }
            if left != right { return left < right }
        }
        return lhs.components.count < rhs.components.count
    }

    private static func isBuildMetadata(_ part: Substring) -> Bool {
        !part.isEmpty && part.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { identifier in
            !identifier.isEmpty && identifier.utf8.allSatisfy {
                (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45
            }
        }
    }
}
