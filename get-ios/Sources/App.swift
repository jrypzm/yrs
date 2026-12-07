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
        return true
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
