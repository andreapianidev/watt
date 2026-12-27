import Foundation

/// Da quanto il sistema sta limitando le prestazioni, e quanto lo ha fatto
/// in tutto da quando Watt e' aperto.
struct ThrottleLog {

    private(set) var isLimited = false
    /// Inizio dello stato attuale, limitato o no.
    private(set) var since: Date?
    /// Quante volte e' iniziata una limitazione.
    private(set) var episodes = 0
    private var startedAt: Date?
    private var closedSeconds: TimeInterval = 0

    mutating func record(limited: Bool, at now: Date = Date()) {
        if startedAt == nil { startedAt = now }
        guard since == nil || limited != isLimited else { return }
        if isLimited, let since { closedSeconds += now.timeIntervalSince(since) }
        if limited { episodes += 1 }
        isLimited = limited
        since = now
    }

    func limitedSeconds(at now: Date = Date()) -> TimeInterval {
        closedSeconds + (isLimited ? now.timeIntervalSince(since ?? now) : 0)
    }

    /// Quota del tempo osservato passata sotto limitazione (0...1).
    func limitedShare(at now: Date = Date()) -> Double? {
        guard let startedAt, now > startedAt else { return nil }
        return limitedSeconds(at: now) / now.timeIntervalSince(startedAt)
    }
}
