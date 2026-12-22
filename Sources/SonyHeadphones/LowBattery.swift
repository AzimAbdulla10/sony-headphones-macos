/// Decides when to warn about the battery: once at 20% and once more at 10%, then not again
/// until it has been charged.
struct LowBatteryWatch: Equatable {
    static let thresholds = [10, 20]
    private var warnedAt: Int?

    /// True if this reading calls for a warning that hasn't been given yet.
    mutating func warns(level: Int, charging: Bool) -> Bool {
        // A little above the threshold, so a reading that wavers around 20% doesn't warn twice.
        if charging || level > 25 { warnedAt = nil; return false }
        guard let threshold = Self.thresholds.first(where: { level <= $0 }),
              threshold < warnedAt ?? .max else { return false }
        warnedAt = threshold
        return true
    }
}
