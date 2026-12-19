import Foundation
import IslaCore

/// Looks for a newer release on GitHub: 30 s after launch, then once a day. Nothing is sent but the request
/// itself; nothing is downloaded or installed. Sleeps in between: no work while waiting.
@MainActor @Observable
final class UpdateChecker {
    /// The newer version, "0.17"; nil when this one is the latest (or it hasn't been checked).
    private(set) var available: String? = UserDefaults.standard.string(forKey: "updateNotified")
        .flatMap { AppVersion.isNewer($0, than: UpdateChecker.current) ? $0 : nil } // known from an earlier check
    var enabled = UserDefaults.standard.object(forKey: "checkUpdates") as? Bool ?? true {
        didSet { UserDefaults.standard.set(enabled, forKey: "checkUpdates"); start() }
    }
    /// A version not announced before: the island shows it once.
    @ObservationIgnored var onNew: ((String) -> Void)?
    @ObservationIgnored private var task: Task<Void, Never>?

    static let releases = URL(string: "https://github.com/Ziromap/dynamic-notch/releases/latest")!
    private static let api = URL(string: "https://api.github.com/repos/Ziromap/dynamic-notch/releases/latest")!
    private static let session = URLSession(configuration: .ephemeral) // no cookies or cache kept

    static var current: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    func start() {
        task?.cancel()
        guard enabled else { available = nil; return }
        // QA: ISLA_UPDATE=0.99 pretends that version is out, without asking GitHub.
        // With ISLA_SECTION (a screenshot of Ajustes) it only fills in Acerca de, without the alert.
        let env = ProcessInfo.processInfo.environment
        if let demo = env["ISLA_UPDATE"] {
            available = demo
            guard env["ISLA_SECTION"] == nil else { return }
            task = Task { [weak self] in
                try? await Task.sleep(for: .seconds(1))
                self?.onNew?(demo)
            }
            return
        }
        guard Self.current != "dev" else { return } // swift run / QA never asks GitHub
        task = Task { [weak self] in
            try? await Task.sleep(for: .seconds(30)) // not while the Mac is busy logging in
            while !Task.isCancelled {
                guard let self else { return }
                let answered = await self.check()
                try? await Task.sleep(for: .seconds(answered ? 86_400 : 3_600)) // offline: try again in an hour
            }
        }
    }

    /// False when GitHub couldn't be reached.
    private func check() async -> Bool {
        var request = URLRequest(url: Self.api, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await Self.session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String else { return false }
        guard json["draft"] as? Bool != true, json["prerelease"] as? Bool != true,
              !Task.isCancelled, enabled else { return true }
        guard AppVersion.isNewer(tag, than: Self.current) else { available = nil; return true }
        let version = AppVersion.clean(tag)
        available = version
        if UserDefaults.standard.string(forKey: "updateNotified") != version { onNew?(version) } // onNew marks it told
        return true
    }
}
