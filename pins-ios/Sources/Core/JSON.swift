// Small helpers for reading Pinterest's JSON. Foundation only (no UIKit), so the core can be tested on Linux.

import Foundation

typealias JSON = [String: Any]

extension Dictionary where Key == String, Value == Any {
    func s(_ k: String) -> String { self[k] as? String ?? "" }
    func i(_ k: String) -> Int { JV.int(self[k]) }
    func b(_ k: String) -> Bool { JV.bool(self[k]) }
    func o(_ k: String) -> JSON { self[k] as? JSON ?? [:] }
    func a(_ k: String) -> [JSON] { self[k] as? [JSON] ?? [] }
}

/// Numbers and flags come back as NSNumber on Apple platforms and as Int/Double/Bool on Linux.
enum JV {
    static func int(_ v: Any?) -> Int {
        switch v {
        case let n as Int: return n
        case let d as Double: return Int(d)
        case let n as NSNumber: return n.intValue
        case let s as String: return Int(s) ?? 0
        default: return 0
        }
    }

    static func bool(_ v: Any?) -> Bool {
        switch v {
        case let b as Bool: return b
        case let n as NSNumber: return n.boolValue
        default: return false
        }
    }
}

/// Everything that can go wrong talking to Pinterest, worded for the screen.
enum APIError: Error, Sendable, Equatable, CustomStringConvertible {
    case http(Int)
    case offline(String)
    case expired
    case refused(String)
    case bad

    var description: String {
        switch self {
        case .http(404): return "Not found."
        case .http(412): return "Pinterest wants you signed in for this."
        case .http(429): return "Pinterest says too many requests. Wait a minute and pull down to try again."
        case .http(let c): return "Pinterest answered \(c). Pull down to try again."
        case .offline(let m): return m
        case .expired: return "Your Pinterest sign-in expired. Sign in again to see this."
        case .refused(let m): return m
        case .bad: return "Pinterest sent something unexpected. Pull down to try again."
        }
    }
}

/// One page of anything, and the bookmark for the next page (nil at the end).
struct Page<T: Sendable>: Sendable {
    var items: [T]
    var next: String?
}
