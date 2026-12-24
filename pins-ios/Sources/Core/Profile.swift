// Finding your own username in your signed-in Pinterest home page (Pinterest has no "who am I" request).

import Foundation

enum Profile {
    /// The viewer's username: a "username" sitting next to a field only your own account object carries.
    static func username(in html: String) -> String? {
        for marker in ["\"has_password\"", "\"is_email_verified\"", "\"login_state\"", "\"email\""] {
            var from = html.startIndex
            while let mr = html.range(of: marker, range: from ..< html.endIndex) {
                let lo = html.index(mr.lowerBound, offsetBy: -1400, limitedBy: html.startIndex) ?? html.startIndex
                let hi = html.index(mr.upperBound, offsetBy: 1400, limitedBy: html.endIndex) ?? html.endIndex
                if let u = firstString(String(html[lo ..< hi]), key: "username"), (3 ... 40).contains(u.count) { return u }
                from = mr.upperBound
            }
        }
        return nil
    }

    private static func firstString(_ s: String, key: String) -> String? {
        guard let r = s.range(of: "\"\(key)\":\"") ?? s.range(of: "\"\(key)\": \"") else { return nil }
        let v = String(s[r.upperBound...].prefix { $0 != "\"" })
        return v.isEmpty ? nil : v
    }
}
