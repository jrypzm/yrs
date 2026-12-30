// Only an experiment: how does iOS 15's own clock hand want to be asked, and does it move?
import SwiftUI
import UIKit
import WidgetKit

var log_ = ""
func note(_ s: String) { log_ += s + "\n"; NSLog("probe %@", s); try? log_.write(toFile: NSHomeDirectory() + "/tmp/probe.txt", atomically: true, encoding: .utf8) }

struct Ask: Decoder {
    var codingPath: [CodingKey] = [], userInfo: [CodingUserInfoKey: Any] = [:], depth = 0
    func container<K: CodingKey>(keyedBy: K.Type) throws -> KeyedDecodingContainer<K> { note("\(pad)keyed by \(K.self)"); return KeyedDecodingContainer(Keyed<K>(depth: depth, codingPath: codingPath)) }
    func unkeyedContainer() throws -> UnkeyedDecodingContainer { note("\(pad)a list"); return List(depth: depth, codingPath: codingPath) }
    func singleValueContainer() throws -> SingleValueDecodingContainer { note("\(pad)one value"); return One(depth: depth, codingPath: codingPath) }
    var pad: String { String(repeating: "  ", count: depth) }
}
func give<T: Decodable>(_ t: T.Type, _ d: Int, _ k: String) throws -> T {
    let p = String(repeating: "  ", count: d); note("\(p)\(k): \(T.self)")
    if let v = 60.0 as? T { return v }; if let v = CGFloat(0.5) as? T { return v }; if let v = "GMT" as? T { return v }; if let v = false as? T { return v }; if let v = 3 as? T { return v }; if let v = UInt8(3) as? T { return v }; if let v = UInt32(3) as? T { return v }; if let v = Float(0.5) as? T { return v }
    return try T(from: Ask(depth: d + 1))
}
struct Keyed<K: CodingKey>: KeyedDecodingContainerProtocol {
    let depth: Int; var codingPath: [CodingKey]
    var allKeys: [K] { let a = ["custom", "secondHand", "0", "1"].compactMap { K(stringValue: $0) }; note("asked for all keys, known: \(a)"); return a.isEmpty ? [] : [a[0]] }
    func contains(_ k: K) -> Bool { note("contains \(k.stringValue) \(k.intValue as Any)"); return true }
    func decodeNil(forKey k: K) throws -> Bool { note("nil? \(k.stringValue)"); return false }
    func decode<T: Decodable>(_ t: T.Type, forKey k: K) throws -> T { try give(t, depth, k.stringValue + " (\(k.intValue as Any))") }
    func nestedContainer<N: CodingKey>(keyedBy: N.Type, forKey k: K) throws -> KeyedDecodingContainer<N> { note("nested \(k.stringValue) \(N.self)"); return KeyedDecodingContainer(Keyed<N>(depth: depth + 1, codingPath: [])) }
    func nestedUnkeyedContainer(forKey k: K) throws -> UnkeyedDecodingContainer { note("list in \(k.stringValue)"); return List(depth: depth + 1, codingPath: []) }
    func superDecoder() throws -> Decoder { Ask(depth: depth + 1) }
    func superDecoder(forKey k: K) throws -> Decoder { Ask(depth: depth + 1) }
}
struct List: UnkeyedDecodingContainer {
    let depth: Int; var codingPath: [CodingKey], count: Int? = 9, isAtEnd = false, currentIndex = 0
    init(depth: Int, codingPath: [CodingKey]) { self.depth = depth; self.codingPath = codingPath }
    mutating func decodeNil() throws -> Bool { false }
    mutating func decode<T: Decodable>(_ t: T.Type) throws -> T { currentIndex += 1; return try give(t, depth, "[\(currentIndex)]") }
    mutating func nestedContainer<N: CodingKey>(keyedBy: N.Type) throws -> KeyedDecodingContainer<N> { KeyedDecodingContainer(Keyed<N>(depth: depth + 1, codingPath: [])) }
    mutating func nestedUnkeyedContainer() throws -> UnkeyedDecodingContainer { self }
    mutating func superDecoder() throws -> Decoder { Ask(depth: depth + 1) }
}
struct One: SingleValueDecodingContainer {
    let depth: Int; var codingPath: [CodingKey]
    func decodeNil() -> Bool { false }
    func decode<T: Decodable>(_ t: T.Type) throws -> T { try give(t, depth, "value") }
}
struct Box: Encodable { let v: Encodable; func encode(to e: Encoder) throws { try v.encode(to: e) } }

func turned<M: ViewModifier>(_ v: AnyView, _ m: M) -> AnyView { AnyView(v.modifier(m)) }
func hand(_ t: Any.Type, _ json: String, _ v: AnyView) -> AnyView? {
    guard let d = t as? Decodable.Type else { return nil }
    func open<T: Decodable>(_ t: T.Type) throws -> Any { try JSONDecoder().decode(T.self, from: Data(json.utf8)) }
    do { guard let m = try _openExistential(d, do: open) as? any ViewModifier else { note("not a modifier"); return nil }; return turned(v, m) } catch { note("json \(json.prefix(160)): \(error)"); return nil }
}

@main final class App: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds), r = UIViewController(); w.rootViewController = r; w.backgroundColor = .black; w.makeKeyAndVisible(); window = w
        note("iOS \(UIDevice.current.systemVersion), widgets known: \(WidgetFamily.systemMedium)")
        guard let t = _typeByName("9WidgetKit24_ClockHandRotationEffectV") else { note("no such type"); return true }
        note("type \(t), decodable \(t is Decodable.Type), modifier \(t is any ViewModifier.Type)")
        do {
            func ask<T: Decodable>(_ t: T.Type) throws -> Any { try T(from: Ask()) }
            let v = try _openExistential(t as! Decodable.Type, do: ask); note("made: \(v)")
            for (n, c) in Mirror(reflecting: v).children { note("  has \(n ?? "?") = \(c) : \(type(of: c))") }
            let j = try JSONEncoder().encode(Box(v: v as! Encodable)), s = String(decoding: j, as: UTF8.self); note("json \(s)")
            // which way it turns, how fast, and from when: a red hand, looked at from time to time
            for (i, (p, z)) in [(60.0, "GMT"), (60.0, "Asia/Kolkata"), (7200.0, "GMT"), (7200.0, "Asia/Kolkata"), (5400.0, "GMT")].enumerated() {
                let u = s.replacingOccurrences(of: ":60", with: ":\(p)").replacingOccurrences(of: "GMT", with: z)
                let hv = AnyView(ZStack { Color.black; Rectangle().fill(Color.red).frame(width: 6, height: 40).offset(y: -20) }.frame(width: 80, height: 80))
                guard let x = hand(t, u, hv) else { continue }
                if i == 0 { note("sent \(u)") }
                let h = UIHostingController(rootView: x); h.view.backgroundColor = .black; h.view.frame = CGRect(x: 20 + (i % 3) * 100, y: 100 + (i / 3) * 100, width: 80, height: 80); h.view.tag = i + 1; r.view.addSubview(h.view)
                note("place \(i): period \(p), \(z)")
            }
        } catch { note("could not: \(error)") }
        for k in 0..<4 { DispatchQueue.main.asyncAfter(deadline: .now() + 2 + Double(k) * 7.3) {
            let now = Date()
            for v in r.view.subviews {
                let f = UIGraphicsImageRendererFormat(); f.scale = 1; let i = UIGraphicsImageRenderer(size: v.bounds.size, format: f).image { _ in v.drawHierarchy(in: v.bounds, afterScreenUpdates: false) }.cgImage!
                var p = [UInt8](repeating: 0, count: 80 * 80 * 4); CGContext(data: &p, width: 80, height: 80, bitsPerComponent: 8, bytesPerRow: 320, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.draw(i, in: CGRect(x: 0, y: 0, width: 80, height: 80))
                var x = 0.0, y = 0.0, n = 0.0; for b in 0..<80 { for a in 0..<80 { let q = Double(p[(b * 80 + a) * 4]); x += Double(a) * q; y += Double(b) * q; n += q } }
                let deg = n > 0 ? atan2(x / n - 39.5, 39.5 - y / n) * 180 / .pi : .nan
                note(String(format: "at %.2f place %d: %.1f degrees", now.timeIntervalSince1970, v.tag - 1, deg < 0 ? deg + 360 : deg))
            }
            if k == 3 { note("done") }
        } }
        return true
    }
}
