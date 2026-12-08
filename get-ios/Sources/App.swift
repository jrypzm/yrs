// yrs. get — a simple YouTube audio downloader for iPhone. Native UIKit; the audio is found and
// decoded on-device (YouTubeKit, local-only), downloaded with URLSession, saved where you choose.

import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        _ = Downloader.shared
        ensureFolderVisible()
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.overrideUserInterfaceStyle = .dark
        w.backgroundColor = .black
        w.tintColor = .white
        w.rootViewController = RootViewController()
        w.makeKeyAndVisible()
        window = w
        Downloader.shared.kick()   // resume any downloads left unfinished when the app last closed
        return true
    }

    // A YouTube link shared to "yrs. get" (from the share sheet) arrives here as
    // yrsget://download?url=…  — we hand the link to the very same queue the Download button uses.
    // The app is already in the foreground by the time this runs, so sharing a video starts its
    // download straight away and you watch it in the list, no pasting.
    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        guard url.scheme?.lowercased() == "yrsget",
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let link = comps.queryItems?.first(where: { $0.name == "url" })?.value?
                  .trimmingCharacters(in: .whitespacesAndNewlines),
              !link.isEmpty else { return false }
        Downloader.shared.add(link)
        return true
    }

    // Coming back to the app: nudge the queue so anything interrupted while we were away picks back up.
    func applicationWillEnterForeground(_ application: UIApplication) {
        Downloader.shared.kick()
    }

    // Make this app's folder appear in Files (On My iPhone → yrs. get) right away, so downloads
    // saved here are easy to reach. iOS only lists an app there once its folder isn't empty.
    private func ensureFolderVisible() {
        let docs = Downloader.shared.docs
        let items = ((try? FileManager.default.contentsOfDirectory(atPath: docs.path)) ?? []).filter { !$0.hasPrefix(".") }
        guard items.isEmpty else { return }
        let note = """
        Your downloads are saved here (unless you pick another folder in the app).

        You can drag these audio files into yrs. music, or anywhere else, from the Files app.

        (You can delete this note.)
        """
        try? note.data(using: .utf8)?.write(to: docs.appendingPathComponent("Downloads save here.txt"))
    }
}
