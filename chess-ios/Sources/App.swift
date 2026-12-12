// yrs. chess: an offline chess app for iPhone, tuned for the iPhone 6s. Native UIKit, no libraries, no
// ads, no accounts, no network: nothing leaves the phone.
//
// Four tabs: Play (four bots: Easy and Medium are human-like on the app's own engine, Hard and Extreme
// are Stockfish 11; talking bots, a crown ladder, Chess960, clocks, pass & play, and an Analysis Board
// that imports PGN or FEN), Learn (lessons with animated diagrams, an Opening Trainer with spaced
// repetition, Coordinates and find-all-checks/captures drills), Puzzles (3,800+ Lichess puzzles offline:
// rated, streak, daily, by theme, Puzzle Rush, Survival, practice) and Me (stats, bot ladder, recent
// games with Quick/Deep Game Review, key moments, Explore and PGN export, settings). Three original
// coaches (Hype, Sage, Grandpa) explain moves from facts the app checks (Facts.swift, gated in CI by
// -demo coachtest), with an optional on-device voice.

import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private let launchTime = CACurrentMediaTime()

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.overrideUserInterfaceStyle = .dark
        window = w
        rebuild(tab: 0, pushSettings: false)
        w.makeKeyAndVisible()
        demo()
        logFirstFrame()
        // Boot Stockfish in the background (a few hundred ms) so the first hint or bot move is instant.
        EngineService.shared.run({ _ in Stockfish.start() }) { _ in }
        return true
    }

    /// Build (or rebuild, after the appearance changes) every screen with the current palette.
    func rebuild(tab: Int, pushSettings: Bool) {
        styleBars()
        let tabs = UITabBarController()
        func nav(_ vc: UIViewController, _ title: String, _ symbol: String) -> UINavigationController {
            let n = UINavigationController(rootViewController: vc)
            n.navigationBar.prefersLargeTitles = true
            n.tabBarItem = UITabBarItem(title: title, image: .sym(symbol, 17, .medium), selectedImage: .sym(symbol, 17, .bold))
            return n
        }
        tabs.viewControllers = [
            nav(PlayVC(), "Play", "checkerboard.rectangle"),
            nav(LearnVC(), "Learn", "graduationcap.fill"),
            nav(PuzzlesVC(), "Puzzles", "puzzlepiece.fill"),
            nav(MeVC(), "Me", "person.crop.circle.fill"),
        ]
        tabs.selectedIndex = tab
        window?.backgroundColor = Palette.bg
        window?.tintColor = Palette.accent
        window?.rootViewController = tabs
        if pushSettings, let n = tabs.selectedViewController as? UINavigationController {
            n.pushViewController(SettingsVC(), animated: false)
        }
    }

    private func styleBars() {
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = Palette.bg
        bar.shadowColor = .clear
        bar.titleTextAttributes = [.foregroundColor: Palette.text, .font: UIFont.sf(17, .semibold)]
        bar.largeTitleTextAttributes = [.foregroundColor: Palette.text, .font: UIFont.sf(34, .bold)]
        UINavigationBar.appearance().standardAppearance = bar
        UINavigationBar.appearance().scrollEdgeAppearance = bar
        UINavigationBar.appearance().compactAppearance = bar
        UINavigationBar.appearance().tintColor = Palette.accent

        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = Settings.shared.amoled ? .black : Palette.card
        tab.shadowColor = Palette.stroke
        for item in [tab.stackedLayoutAppearance, tab.inlineLayoutAppearance, tab.compactInlineLayoutAppearance] {
            item.normal.iconColor = Palette.tertiary
            item.normal.titleTextAttributes = [.foregroundColor: Palette.tertiary, .font: UIFont.sf(10, .medium)]
            item.selected.iconColor = Palette.accent
            item.selected.titleTextAttributes = [.foregroundColor: Palette.accent, .font: UIFont.sf(10, .semibold)]
        }
        UITabBar.appearance().standardAppearance = tab
        if #available(iOS 15.0, *) { UITabBar.appearance().scrollEdgeAppearance = tab }
    }

    // MARK: Build-machine demos: screenshots and the perft correctness gate (`-demo <name>`)

    private func demo() {
        guard let d = UserDefaults.standard.string(forKey: "demo"),
              let tabs = window?.rootViewController as? UITabBarController else { return }
        func push(_ vc: UIViewController, tab: Int = 0) {
            tabs.selectedIndex = tab
            (tabs.selectedViewController as? UINavigationController)?.pushViewController(vc, animated: false)
        }
        func played(_ ucis: [String]) -> Game {
            let g = Game(mode: .bot(level: .hard, humanWhite: true))
            for u in ucis { if let m = g.position.move(uci: u) { _ = g.play(m) } }
            return g
        }
        let ruy = ["e2e4", "e7e5", "g1f3", "b8c6", "f1b5", "a7a6", "b5a4", "g8f6", "e1g1", "f8e7"]
        switch d {
        case "perft": runPerft()
        case "coachtest":
            DispatchQueue.global(qos: .userInitiated).async {
                let (_, report) = FactEngine.selfTest()
                if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                    try? report.write(to: dir.appendingPathComponent("coachtest.txt"), atomically: true, encoding: .utf8)
                }
            }
        case "game": push(GameVC(game: Game(mode: .bot(level: .hard, humanWhite: true)), whiteBottom: true, coach: true))
        case "mid": push(GameVC(game: played(ruy), whiteBottom: true, coach: true))
        case "chess960":
            let g = Game(mode: .bot(level: .medium, humanWhite: true), fen: Chess960.fen(105), chess960: true)
            for u in ["e2e4", "e7e5", "d2d4"] { if let m = g.position.move(uci: u) { g.play(m) } }
            push(GameVC(game: g, whiteBottom: true, coach: true))
        case "clock":
            let g = played(ruy); g.timeControl = TimeControl(base: 300, inc: 0)
            push(GameVC(game: g, whiteBottom: true, coach: true, clockLeft: [251.4, 18.6]))
        case "narrow":
            // A 320-point-wide window (iPhone SE 1st gen / 5s size) to prove the game screen fits.
            window?.frame = CGRect(x: (UIScreen.main.bounds.width - 320) / 2, y: 0, width: 320, height: 568)
            push(GameVC(game: played(ruy), whiteBottom: true, coach: true))
        case "setup": push(BotSetupVC())
        case "learn": tabs.selectedIndex = 1
        case "lesson": if let l = Lessons.all.first { push(LessonVC(lesson: l), tab: 1) }
        case "puzzles": tabs.selectedIndex = 2
        case "puzzle": push(PuzzleVC(mode: .rated), tab: 2)
        case "me": tabs.selectedIndex = 3
        case "settings": push(SettingsVC(), tab: 3)
        case "coach":
            let s = SettingsVC(); push(s, tab: 3)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { s.revealCoach() }
        case "review":
            let g = played(ruy + ["f1e1", "b7b5", "a4b3", "d7d6", "c2c3", "e8g8", "h2h3", "c6a5", "b3c2", "c7c5"])
            push(ReviewVC(startFEN: g.startFEN, moves: g.moves, humanWhite: true))
        case "reviewkey":
            let g = played(["e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6", "h5f7"])
            let r = ReviewVC(startFEN: g.startFEN, moves: g.moves, humanWhite: true, result: "1-0", names: ("You", "Pip"))
            r.jumpToKeyWhenDone = true
            push(r)
        case "rush": push(PuzzleVC(mode: .rush(180)))
        case "opening": if let l = Repertoire.all.first { push(OpeningDrillVC(line: l, queue: false)) }
        case "vision": push(VisionDrillVC(kind: .checks))
        case "explore":
            push(ReviewVC(startFEN: "r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4", moves: [], humanWhite: nil, explore: true))
        default: break
        }
    }

    /// Build-machine demos only: how long the main thread was busy before the first screen could draw.
    /// screens.sh prints it next to each screenshot, so a slow launch shows up as a number, not a black PNG.
    private func logFirstFrame() {
        guard let d = UserDefaults.standard.string(forKey: "demo") else { return }
        let t0 = launchTime
        DispatchQueue.main.async {
            let ms = Int((CACurrentMediaTime() - t0) * 1000)
            guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
            try? "\(d): main thread free after \(ms) ms\n".write(to: dir.appendingPathComponent("firstframe.txt"), atomically: true, encoding: .utf8)
        }
    }

    /// Run the move-generator exam and leave the result in Documents/perft.txt for the CI gate to read.
    private func runPerft() {
        DispatchQueue.global(qos: .userInitiated).async {
            let (_, perft) = Perft.run()
            // Prove the bundled Stockfish boots and answers (reported in the build log, not a gate).
            // It goes through the engine queue like every other Stockfish call.
            EngineService.shared.run({ _ -> String in
                let t0 = Date()
                guard let r = Stockfish.search(fen: "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1", movetime: 300) else {
                    return "STOCKFISH: NO ANSWER"
                }
                return String(format: "STOCKFISH: OK bestmove %@ score %d in %.2fs", r.best, r.score, Date().timeIntervalSince(t0))
            }, done: { sf in
                let report = perft + "\n" + sf
                if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                    try? report.write(to: dir.appendingPathComponent("perft.txt"), atomically: true, encoding: .utf8)
                }
            })
        }
    }
}
