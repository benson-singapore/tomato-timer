import Foundation
import SwiftData

@Model
final class FocusSession {
    private(set) var start: Date
    private(set) var end: Date
    private(set) var duration: TimeInterval
    private(set) var phase: TimerPhase
    private(set) var tag: String?

    init(start: Date, end: Date, duration: TimeInterval, tag: String? = nil) {
        self.start = start
        self.end = end
        self.duration = duration
        self.phase = .focus
        self.tag = tag
    }
}
