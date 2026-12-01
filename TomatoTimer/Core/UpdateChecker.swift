import AppKit
import Foundation
import Observation
import OSLog

struct UpdateRelease: Equatable {
    let version: String
    let url: URL
    fileprivate let comparisonVersion: StableVersion
}

@MainActor
protocol UpdateNetworking {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

@MainActor
protocol UpdateCheckingClock {
    var now: Date { get }
    func sleep(for duration: Duration) async throws
}

@MainActor
@Observable
final class UpdateChecker {
    static let repositoryURL = URL(string: "https://github.com/benson-singapore/tomato-timer")!
    private static let releaseEndpoint = URL(string: "https://api.github.com/repos/benson-singapore/tomato-timer/releases/latest")!
    private static let startupDelay = Duration.seconds(5)
    private static let periodicInterval = Duration.seconds(86_400)
    private static let staleInterval: TimeInterval = 21_600

    let currentVersion: AppVersion
    private(set) var latestRelease: UpdateRelease?
    private(set) var lastCheckedAt: Date?
    private(set) var isChecking = false
    var hasNewerRelease: Bool {
        guard let release = latestRelease, let installedVersion,
              release.comparisonVersion > installedVersion else { return false }
        return true
    }
    var hasUpdate: Bool {
        guard hasNewerRelease, let release = latestRelease else { return false }
        return ignoredVersion.map { release.comparisonVersion > $0 } ?? true
    }

    private let installedVersion: StableVersion?
    private let settings: Settings
    private let network: any UpdateNetworking
    private let clock: any UpdateCheckingClock
    private let defaults: UserDefaults
    private let openURL: (URL) -> Bool
    private let logger = Logger(subsystem: "com.benson.TomatoTimer", category: "Updates")
    private var ignoredVersion: StableVersion?
    @ObservationIgnored private var automaticTask: Task<Void, Never>?
    @ObservationIgnored private var inFlight: Task<Bool, Never>?

    convenience init(settings: Settings) {
        self.init(settings: settings, currentVersion: AppVersion(), network: GitHubUpdateNetwork(),
                  clock: SystemUpdateClock(), openURL: { NSWorkspace.shared.open($0) })
    }

    init(settings: Settings, currentVersion: AppVersion, network: any UpdateNetworking,
         clock: any UpdateCheckingClock, defaults: UserDefaults = .standard,
         openURL: @escaping (URL) -> Bool) {
        self.settings = settings
        self.currentVersion = currentVersion
        installedVersion = StableVersion(tag: currentVersion.version)
        self.network = network
        self.clock = clock
        self.defaults = defaults
        self.openURL = openURL
        lastCheckedAt = defaults.object(forKey: Key.lastCheckedAt) as? Date
        ignoredVersion = defaults.string(forKey: Key.ignoredVersion).flatMap(StableVersion.init(tag:))
    }

    deinit {
        automaticTask?.cancel()
        inFlight?.cancel()
    }

    func startAutomaticChecks() {
        guard automaticTask == nil else { return }
        automaticTask = Task { [weak self, clock] in
            var delay = Self.startupDelay
            while !Task.isCancelled {
                do { try await clock.sleep(for: delay) }
                catch { return }
                guard !Task.isCancelled, let self else { return }
                let startedAt = clock.now
                if self.settings.autoCheckUpdates { await self.checkNow() }
                let elapsed = max(0, clock.now.timeIntervalSince(startedAt))
                delay = max(.zero, Self.periodicInterval - .seconds(elapsed))
            }
        }
    }

    func checkIfStale() async {
        guard settings.autoCheckUpdates,
              lastCheckedAt.map({ clock.now.timeIntervalSince($0) > Self.staleInterval }) ?? true else { return }
        await checkNow()
    }

    /// Returns true for a successful response, even when it has no eligible update.
    @discardableResult
    func checkNow() async -> Bool {
        if let inFlight { return await inFlight.value }

        var request = URLRequest(url: Self.releaseEndpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("TomatoTimer/\(currentVersion.version)", forHTTPHeaderField: "User-Agent")
        isChecking = true
        let task = Task { [weak self, network] in
            defer {
                self?.inFlight = nil
                self?.isChecking = false
            }
            do {
                let (data, response) = try await network.data(for: request)
                guard (200..<300).contains(response.statusCode) else { throw CheckError.httpStatus(response.statusCode) }
                let payload = try JSONDecoder().decode(ReleasePayload.self, from: data)
                try self?.apply(payload)
                return true
            } catch {
                self?.logger.error("Update check failed: \(String(describing: error), privacy: .public)")
                return false
            }
        }
        inFlight = task
        return await task.value
    }

    func ignore(version: String) {
        guard let version = StableVersion(tag: version),
              ignoredVersion.map({ version > $0 }) ?? true else { return }
        ignoredVersion = version
        defaults.set(version.normalized, forKey: Key.ignoredVersion)
    }

    @discardableResult
    func openReleasePage() -> Bool {
        guard let latestRelease else { return false }
        return openURL(latestRelease.url)
    }

    private func apply(_ payload: ReleasePayload) throws {
        if !payload.draft, !payload.prerelease, let version = StableVersion(tag: payload.tagName) {
            let url = payload.htmlURL
            guard url.scheme == "https", url.host == Self.repositoryURL.host,
                  url.path.hasPrefix(Self.repositoryURL.path + "/releases/tag/") else {
                throw CheckError.invalidReleaseURL
            }
            let displayVersion = payload.tagName.hasPrefix("v") ? String(payload.tagName.dropFirst()) : payload.tagName
            latestRelease = UpdateRelease(version: displayVersion, url: url, comparisonVersion: version)
        }
        let checkedAt = clock.now
        lastCheckedAt = checkedAt
        defaults.set(checkedAt, forKey: Key.lastCheckedAt)
    }

    private enum Key {
        static let lastCheckedAt = "updates.lastCheckedAt"
        static let ignoredVersion = "updates.ignoredVersion"
    }

    private enum CheckError: Error {
        case httpStatus(Int)
        case nonHTTPResponse
        case invalidReleaseURL
    }

    private struct ReleasePayload: Decodable {
        let tagName: String
        let htmlURL: URL
        let draft: Bool
        let prerelease: Bool

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
            case draft, prerelease
        }
    }

    private struct GitHubUpdateNetwork: UpdateNetworking {
        private let session: URLSession = {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForResource = 10
            return URLSession(configuration: configuration)
        }()

        func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            let (data, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse else { throw CheckError.nonHTTPResponse }
            return (data, response)
        }
    }

    private struct SystemUpdateClock: UpdateCheckingClock {
        var now: Date { Date() }
        func sleep(for duration: Duration) async throws { try await Task.sleep(for: duration) }
    }
}
