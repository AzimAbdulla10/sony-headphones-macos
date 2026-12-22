import Foundation
import os

/// Asks GitHub once a day whether there is a newer release. It only tells: downloading and
/// installing stay with the user, as the app isn't signed for updating itself.
@MainActor
final class Updates: ObservableObject {
    static let shared = Updates()
    static let releasePage = URL(string: "https://github.com/AzimAbdulla10/sony-headphones-macos/releases/latest")
    private static let latest = URL(string: "https://api.github.com/repos/AzimAbdulla10/sony-headphones-macos/releases/latest")
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "SonyHeadphones", category: "updates")

    /// A newer version than this one, if there is one.
    @Published var available: String?
    /// The version the user said "not now" to.
    @Published var dismissed = UserDefaults.standard.string(forKey: "updateDismissed") {
        didSet { UserDefaults.standard.set(dismissed, forKey: "updateDismissed") }
    }
    private var timer: Timer?

    /// Checks now if a day has passed, and keeps looking every hour whether one has.
    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        }
        checkIfDue()
    }

    private func checkIfDue() {
        let defaults = UserDefaults.standard
        // What the last check found still holds after a relaunch.
        note(latest: defaults.string(forKey: "updateLatest"))
        let last = defaults.object(forKey: "updateChecked") as? Date ?? .distantPast
        guard Prefs.shared.checkForUpdates, Date().timeIntervalSince(last) > 24 * 3600, let url = Self.latest else { return }
        Task {
            do {
                var request = URLRequest(url: url, timeoutInterval: 20)
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                let (data, response) = try await URLSession.shared.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                struct Release: Decodable { let tag_name: String }
                let tag = try JSONDecoder().decode(Release.self, from: data).tag_name
                guard Self.numbers(tag) != nil else { return }
                defaults.set(Date(), forKey: "updateChecked")
                defaults.set(tag, forKey: "updateLatest")
                note(latest: tag)
            } catch {
                // Offline or GitHub is down: the next hourly look tries again.
                Self.log.info("Update check failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func note(latest tag: String?) {
        let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        available = tag.flatMap { Prefs.shared.checkForUpdates && Self.isNewer($0, than: current) ? Self.plain($0) : nil }
    }

    /// "v1.3.1" → "1.3.1"
    nonisolated static func plain(_ tag: String) -> String { tag.hasPrefix("v") ? String(tag.dropFirst()) : tag }

    nonisolated static func numbers(_ version: String) -> [Int]? {
        let parts = plain(version).split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        return parts.isEmpty || parts.contains(nil) ? nil : parts.compactMap { $0 }
    }

    /// Compares number by number: 1.10 is newer than 1.9, and 1.4.0 is the same as 1.4.
    nonisolated static func isNewer(_ a: String, than b: String) -> Bool {
        guard let a = numbers(a), let b = numbers(b) else { return false }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
