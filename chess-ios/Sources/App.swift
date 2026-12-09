// yrs. chess: a light, offline chess app for iPhone. Native UIKit, no libraries, no ads, no accounts,
// nothing leaves the phone. Pass-and-play on one device, or a built-in bot (Easy → Extreme) that runs
// entirely on your phone. Tuned to fit and run smoothly on an iPhone 6s.

import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = Palette.bg
        bar.shadowColor = .clear
        bar.titleTextAttributes = [.foregroundColor: UIColor.white, .font: UIFont.systemFont(ofSize: 17, weight: .semibold)]
        UINavigationBar.appearance().standardAppearance = bar
        UINavigationBar.appearance().scrollEdgeAppearance = bar
        UINavigationBar.appearance().tintColor = Palette.accent

        let nav = UINavigationController(rootViewController: HomeVC())
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.backgroundColor = Palette.bg
        w.overrideUserInterfaceStyle = .dark
        w.tintColor = Palette.accent
        w.rootViewController = nav
        w.makeKeyAndVisible()
        window = w

        demo(nav)
        return true
    }

    /// Only for the build's screenshots and the perft correctness gate: `-demo perft|game|mid`.
    private func demo(_ nav: UINavigationController) {
        guard let d = UserDefaults.standard.string(forKey: "demo") else { return }
        switch d {
        case "perft":
            runPerft()
        case "game":
            nav.pushViewController(GameVC(game: Game(mode: .passPlay), whiteBottom: true), animated: false)
        case "mid":
            let g = Game(mode: .passPlay)
            for uci in ["e2e4", "e7e5", "g1f3", "b8c6", "f1b5", "a7a6", "b5c6", "d7c6", "e1g1"] {
                if let m = g.position.legalMoves().first(where: { $0.uci == uci }) { _ = g.play(m) }
            }
            nav.pushViewController(GameVC(game: g, whiteBottom: true), animated: false)
        default:
            break
        }
    }

    /// Run the move-generator exam and leave the result in Documents/perft.txt for the CI gate to read.
    private func runPerft() {
        DispatchQueue.global(qos: .userInitiated).async {
            let (_, report) = Perft.run()
            if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                try? report.write(to: dir.appendingPathComponent("perft.txt"), atomically: true, encoding: .utf8)
            }
        }
    }

    func applicationDidReceiveMemoryWarning(_ application: UIApplication) {}
}
