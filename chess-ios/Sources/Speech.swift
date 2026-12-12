// The coach's voice: reads coach comments aloud with the on-device AVSpeechSynthesizer (no network).
// Off by default (Settings ▸ Coach voice). Uses the ambient audio session, so it mixes with your music and
// respects the silent switch, and it stops the moment you make a move. The synthesizer is created lazily
// the first time something is spoken, so it costs nothing when the voice is off.

import AVFoundation

enum CoachSpeech {
    private static var synth: AVSpeechSynthesizer?
    private static var sessionReady = false

    static func speak(_ text: String) {
        guard Settings.shared.coachVoice, !text.isEmpty else { return }
        if !sessionReady {
            try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .spokenAudio, options: [.mixWithOthers])
            sessionReady = true
        }
        let s = synth ?? AVSpeechSynthesizer()
        synth = s
        if s.isSpeaking { s.stopSpeaking(at: .immediate) }
        // Speak the words, not the symbols: "Nxe5" reads badly, so expand the SAN a little.
        let u = AVSpeechUtterance(string: spoken(text))
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.02
        u.voice = AVSpeechSynthesisVoice(language: "en-US")
        s.speak(u)
    }

    static func stop() {
        guard let s = synth, s.isSpeaking else { return }
        s.stopSpeaking(at: .immediate)
    }

    /// "Nxe5+" → "knight takes e5, check". Only touches tokens that look like SAN moves.
    static func spoken(_ text: String) -> String {
        let names: [Character: String] = ["N": "knight", "B": "bishop", "R": "rook", "Q": "queen", "K": "king"]
        var words: [String] = []
        for raw in text.split(separator: " ", omittingEmptySubsequences: false) {
            var w = String(raw)
            let trail = w.last.map { ".,!?;:—)".contains($0) } == true ? String(w.removeLast()) : ""
            if w.hasPrefix("O-O-O") { words.append("castles queenside" + trail); continue }
            if w.hasPrefix("O-O") { words.append("castles" + trail); continue }
            let isMove = w.range(of: "^[NBRQK]?[a-h]?[1-8]?x?[a-h][1-8](=[NBRQ])?[+#]?$", options: .regularExpression) != nil
            guard isMove else { words.append(String(raw)); continue }
            var out = ""
            var rest = Substring(w)
            if let f = rest.first, let n = names[f] { out = n + " "; rest = rest.dropFirst() }
            let check = rest.hasSuffix("#") ? ", checkmate" : rest.hasSuffix("+") ? ", check" : ""
            rest = rest.filter { $0 != "+" && $0 != "#" }[...]
            var promo = ""
            if let eq = rest.firstIndex(of: "="), let pc = rest[rest.index(after: eq)...].first, let n = names[pc] {
                promo = " promotes to \(n)"; rest = rest[..<eq]
            }
            out += rest.replacingOccurrences(of: "x", with: " takes ")
            words.append(out + promo + check + trail)
        }
        return words.joined(separator: " ")
    }
}
