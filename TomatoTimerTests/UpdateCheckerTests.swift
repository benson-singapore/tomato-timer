import XCTest
@testable import TomatoTimer

final class UpdateCheckerTests: XCTestCase {
    func testVersionComparisonUsesNumericSegments() throws {
        func version(_ tag: String) throws -> StableVersion { try XCTUnwrap(StableVersion(tag: tag)) }
        XCTAssertGreaterThan(try version("0.1.10"), try version("0.1.9"))
        XCTAssertLessThan(try version("1.0"), try version("1.0.0.1"))
        XCTAssertEqual(try version("1.0"), try version("1.0.0"))
        XCTAssertEqual(try version("v0.1.1"), try version("0.1.1"))
        XCTAssertEqual(try version("v1.0.0+build-1"), try version("1"))
        XCTAssertGreaterThan(try version("1.100000000000000000000"), try version("1.99999999999999999999"))
        XCTAssertNil(StableVersion(tag: "v9.0.0-beta.1"))
        XCTAssertNil(StableVersion(tag: "v9..0"))
    }

    @MainActor
    func testVersionReadsBundleMarketingAndBuildVersions() throws {
        let bundle = Bundle(for: TomatoAppDelegate.self)
        let version = try XCTUnwrap(bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        let build = try XCTUnwrap(bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
        XCTAssertEqual(AppVersion(bundle: bundle).displayText, "版本 \(version) (\(build))")
        XCTAssertEqual(AppVersion(version: "0.1.1", build: "2").displayText, "版本 0.1.1 (2)")
    }

    @MainActor
    func testSuccessfulCheckSendsGitHubRequestAndOpensReleaseURL() async throws {
        let fixture = UpdateFixture()
        let checker = fixture.checker
        XCTAssertFalse(checker.openReleasePage())
        let success = await checker.checkNow()
        XCTAssertTrue(success)
        XCTAssertTrue(checker.hasUpdate)
        XCTAssertEqual(checker.latestRelease?.version, "0.1.10")
        XCTAssertEqual(checker.lastCheckedAt, fixture.clock.now)
        XCTAssertFalse(checker.isChecking)
        let request = try XCTUnwrap(fixture.network.requests.first)
        XCTAssertEqual(request.url?.absoluteString,
                       "https://api.github.com/repos/benson-singapore/tomato-timer/releases/latest")
        XCTAssertEqual(request.timeoutInterval, 10)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/vnd.github+json")
        XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), "TomatoTimer/0.1.9")
        XCTAssertTrue(checker.openReleasePage())
        XCTAssertEqual(fixture.openedURLs, [ReleaseNetwork.releaseURL(tag: "v0.1.10")])
    }

    @MainActor
    func testDraftPrereleaseAndPrereleaseTagAreIgnored() async {
        let fixture = UpdateFixture()
        let checker = fixture.checker
        for payload in [
            ReleaseNetwork.payload(tag: "v2.0.0", draft: true),
            ReleaseNetwork.payload(tag: "v2.0.0", prerelease: true),
            ReleaseNetwork.payload(tag: "v2.0.0-beta.1")
        ] {
            fixture.network.response = .success(payload)
            let success = await checker.checkNow()
            XCTAssertTrue(success)
            XCTAssertNil(checker.latestRelease)
            XCTAssertFalse(checker.hasUpdate)
        }
    }

    @MainActor
    func testEqualOrOlderReleaseDoesNotTriggerUpdate() async {
        let fixture = UpdateFixture()
        for tag in ["v0.1.9", "v0.1.8", "v0.1.9.0"] {
            fixture.network.response = .success(ReleaseNetwork.payload(tag: tag))
            await fixture.checker.checkNow()
            XCTAssertFalse(fixture.checker.hasUpdate)
        }
    }

    @MainActor
    func testFailuresPreserveReleaseAndLastCheckedDate() async {
        let fixture = UpdateFixture()
        let checker = fixture.checker
        await checker.checkNow()
        let release = checker.latestRelease
        let lastCheckedAt = checker.lastCheckedAt
        fixture.clock.advance(by: 3600)

        let failures: [Result<Data, Error>] = [
            .failure(URLError(.notConnectedToInternet)),
            .success(Data("not JSON".utf8)),
            .success(ReleaseNetwork.payload(tag: "v9", url: "file:///tmp/fake"))
        ]
        for failure in failures {
            fixture.network.response = failure
            let success = await checker.checkNow()
            XCTAssertFalse(success)
            XCTAssertEqual(checker.latestRelease, release)
            XCTAssertEqual(checker.lastCheckedAt, lastCheckedAt)
            XCTAssertTrue(checker.hasUpdate)
            XCTAssertFalse(checker.isChecking)
        }
        fixture.network.response = .success(ReleaseNetwork.payload(tag: "v9"))
        fixture.network.statusCode = 403
        let success = await checker.checkNow()
        XCTAssertFalse(success)
        XCTAssertEqual(checker.latestRelease, release)
        XCTAssertEqual(checker.lastCheckedAt, lastCheckedAt)
    }

    @MainActor
    func testAutomaticChecksAfterFiveSecondsAndEveryTwentyFourHours() async {
        let fixture = UpdateFixture()
        let clock = fixture.clock
        defer { clock.finish() }

        let startup = expectation(description: "startup delay")
        clock.didSleep = { delay in
            XCTAssertEqual(delay, .seconds(5))
            startup.fulfill()
        }
        fixture.checker.startAutomaticChecks()
        fixture.checker.startAutomaticChecks()
        await fulfillment(of: [startup], timeout: 2)
        XCTAssertTrue(fixture.network.requests.isEmpty)
        clock.advance(by: 4)
        XCTAssertTrue(fixture.network.requests.isEmpty)

        let firstPeriod = periodScheduled(clock: clock)
        clock.advance(by: 1)
        await fulfillment(of: [firstPeriod], timeout: 2)
        XCTAssertEqual(fixture.network.requests.count, 1)
        XCTAssertEqual(fixture.checker.lastCheckedAt, clock.now)
        clock.advance(by: 86_399)
        XCTAssertEqual(fixture.network.requests.count, 1)

        let nextPeriod = periodScheduled(clock: clock)
        clock.advance(by: 1)
        await fulfillment(of: [nextPeriod], timeout: 2)
        XCTAssertEqual(fixture.network.requests.count, 2)
        XCTAssertEqual(fixture.checker.lastCheckedAt, clock.now)
    }

    @MainActor
    func testFocusCenterStalenessUsesPersistedTimestampAcrossRestart() async {
        let fixture = UpdateFixture()
        await fixture.checker.checkNow()
        let restarted = fixture.makeChecker()
        XCTAssertEqual(restarted.lastCheckedAt, fixture.clock.now)
        fixture.clock.advance(by: 21_600)
        await restarted.checkIfStale()
        XCTAssertEqual(fixture.network.requests.count, 1)

        fixture.clock.advance(by: 1)
        await restarted.checkIfStale()
        XCTAssertEqual(fixture.network.requests.count, 2)
    }

    @MainActor
    func testDisablingAutomaticChecksStillAllowsManualChecks() async {
        let fixture = UpdateFixture()
        let clock = fixture.clock
        defer { clock.finish() }
        XCTAssertTrue(fixture.settings.autoCheckUpdates)
        fixture.settings.autoCheckUpdates = false
        XCTAssertFalse(Settings(defaults: fixture.defaults).autoCheckUpdates)

        let startup = expectation(description: "startup delay")
        clock.didSleep = { _ in startup.fulfill() }
        fixture.checker.startAutomaticChecks()
        await fulfillment(of: [startup], timeout: 2)
        let period = periodScheduled(clock: clock)
        clock.advance(by: 5)
        await fulfillment(of: [period], timeout: 2)
        let nextPeriod = periodScheduled(clock: clock)
        clock.advance(by: 86_400)
        await fulfillment(of: [nextPeriod], timeout: 2)
        await fixture.checker.checkIfStale()
        XCTAssertTrue(fixture.network.requests.isEmpty)
        await fixture.checker.checkNow()
        XCTAssertEqual(fixture.network.requests.count, 1)
    }

    @MainActor
    func testIgnoredVersionPersistsAndHigherVersionShowsAgain() async {
        let fixture = UpdateFixture()
        await fixture.checker.checkNow()
        fixture.checker.ignore(version: "v0.1.10.0")
        XCTAssertFalse(fixture.checker.hasUpdate)
        let restarted = fixture.makeChecker()
        await restarted.checkNow()
        XCTAssertFalse(restarted.hasUpdate)
        fixture.network.response = .success(ReleaseNetwork.payload(tag: "v0.1.11"))
        await restarted.checkNow()
        XCTAssertTrue(restarted.hasUpdate)
    }

    @MainActor
    private func periodScheduled(clock: ManualUpdateClock) -> XCTestExpectation {
        let period = expectation(description: "24-hour interval")
        clock.didSleep = { delay in
            XCTAssertEqual(delay, .seconds(86_400))
            period.fulfill()
        }
        return period
    }
}

@MainActor
private final class UpdateFixture {
    private let suite = "TomatoTimerUpdatesTests.\(UUID())"
    let defaults: UserDefaults
    let settings: Settings
    let clock = ManualUpdateClock()
    let network = ReleaseNetwork()
    private(set) var openedURLs: [URL] = []

    init() {
        defaults = UserDefaults(suiteName: suite)!
        settings = Settings(defaults: defaults)
    }

    deinit { defaults.removePersistentDomain(forName: suite) }

    lazy var checker = makeChecker()

    func makeChecker() -> UpdateChecker {
        UpdateChecker(settings: settings, currentVersion: AppVersion(version: "0.1.9", build: "2"),
                      network: network, clock: clock, defaults: defaults, openURL: { [weak self] url in
            self?.openedURLs.append(url)
            return true
        })
    }
}

@MainActor
private final class ReleaseNetwork: UpdateNetworking {
    private(set) var requests: [URLRequest] = []
    var response: Result<Data, Error> = .success(payload(tag: "v0.1.10"))
    var statusCode = 200

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        let http = HTTPURLResponse(url: request.url!, statusCode: statusCode, httpVersion: nil, headerFields: nil)!
        return (try response.get(), http)
    }

    static func releaseURL(tag: String) -> URL {
        UpdateChecker.repositoryURL.appending(path: "releases/tag/\(tag)")
    }

    static func payload(tag: String, draft: Bool = false, prerelease: Bool = false, url: String? = nil) -> Data {
        try! JSONSerialization.data(withJSONObject: [
            "tag_name": tag, "html_url": url ?? releaseURL(tag: tag).absoluteString,
            "draft": draft, "prerelease": prerelease
        ])
    }
}

@MainActor
private final class ManualUpdateClock: UpdateCheckingClock {
    private(set) var now = Date(timeIntervalSince1970: 1_800_000_000)
    var didSleep: ((Duration) -> Void)?
    private var sleeper: (deadline: Date, continuation: CheckedContinuation<Void, Error>)?

    func sleep(for duration: Duration) async throws {
        let (seconds, attoseconds) = duration.components
        let deadline = now.addingTimeInterval(Double(seconds) + Double(attoseconds) / 1e18)
        try await withCheckedThrowingContinuation { continuation in
            sleeper = (deadline, continuation)
            didSleep?(duration)
        }
    }

    func advance(by seconds: TimeInterval) {
        now.addTimeInterval(seconds)
        guard let sleeper, now >= sleeper.deadline else { return }
        self.sleeper = nil
        sleeper.continuation.resume()
    }

    func finish() {
        let pending = sleeper
        sleeper = nil
        pending?.continuation.resume(throwing: CancellationError())
    }
}
