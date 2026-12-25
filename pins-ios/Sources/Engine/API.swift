// Every Pinterest request the app makes, as async functions. They're built on the main thread (cheap) and
// run and parsed inside the client actor, so a page of pins arrives as ready-made values.

import Foundation

@MainActor
enum API {
    private static var signedIn: Bool { Account.isSignedIn }

    private static func options(_ o: JSON, _ bookmark: String?) -> JSON {
        var o = o
        if let b = bookmark { o["bookmarks"] = [b] }
        return o
    }

    private static func me() async throws -> String {
        guard let name = await Account.whoami(), !name.isEmpty else {
            throw APIError.refused("Couldn't find your Pinterest profile. Pull down to retry, or sign in again.")
        }
        return name
    }

    // MARK: reading

    /// Your home feed (signed in).
    static func home(_ bookmark: String?) async throws -> Page<Pin> {
        try await pinterest.get(.make("UserHomefeedResource", options: options(
            ["field_set_key": "hf_grid", "in_nux": false, "prependPartner": false, "static_feed": false], bookmark), auth: true),
            parse: { Feed.pins($0) })
    }

    /// Search: `scope` "pins" or "videos" (both return pins). `gated: false` gives full pin data signed out.
    /// `guest`: asked signed out (the private section's searches stay out of your Pinterest history and home feed).
    static func search(_ q: String, scope: String = "pins", guest: Bool = false, _ bookmark: String?) async throws -> Page<Pin> {
        try await pinterest.get(searchCall(q, scope, bookmark, guest: guest), parse: { Feed.pins($0) })
    }

    static func searchBoards(_ q: String, _ bookmark: String?) async throws -> Page<Board> {
        try await pinterest.get(searchCall(q, "boards", bookmark)) { Feed.boards($0, searchResults: true) }
    }

    static func searchPeople(_ q: String, _ bookmark: String?) async throws -> Page<Person> {
        try await pinterest.get(searchCall(q, "users", bookmark), parse: { Feed.people($0) })
    }

    private static func searchCall(_ q: String, _ scope: String, _ bookmark: String?, guest: Bool = false) -> Call {
        let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
        return .make("BaseSearchResource", source: "/search/\(scope)/?q=\(enc)&rs=typed", handler: "search/[scope]",
                     options: options(["query": q, "scope": scope, "page_size": 25, "gated": false, "rs": "typed",
                                       "auto_correction_disabled": false, "redux_normalize_feed": true], bookmark),
                     auth: signedIn && !guest, canGuest: true)
    }

    /// Someone's pins.
    static func user(_ name: String, _ bookmark: String?) async throws -> Page<Pin> {
        try await pinterest.get(.make("UserActivityPinsResource", source: "/\(name)/_created/", handler: "[username]/_created",
                                      options: options(["username": name, "field_set_key": "grid_item"], bookmark),
                                      auth: signedIn, canGuest: true), parse: { Feed.pins($0) })
    }

    /// Pinterest's own "More like this". Signed in: the related modules. Signed out those need a login now, so the
    /// related pin feed is used, which only knows numeric ids (signed-out `e1_…` pins get an empty page and the
    /// caller falls back to a word search).
    static func related(_ pin: Pin, _ bookmark: String?) async throws -> Page<Pin> {
        guard pin.hasNumericID else { return Page(items: [], next: nil) }
        if signedIn {
            return try await pinterest.get(.make("RelatedModulesResource", source: "/pin/\(pin.id)/", handler: "pin/[id]",
                options: options(["pin_id": pin.id, "page_size": 25, "add_vase": true, "pins_only": false], bookmark),
                auth: true, canGuest: false), parse: { Feed.pins($0) })
        }
        return try await pinterest.get(.make("RelatedPinFeedResource", source: "/pin/\(pin.id)/", handler: "pin/[id]",
            options: options(["pin": pin.id, "page_size": 25, "add_vase": true, "pins_only": true], bookmark),
            auth: false), parse: { Feed.pins($0) })
    }

    /// Your boards.
    static func boards(_ bookmark: String?) async throws -> Page<Board> {
        let name = try await me()
        return try await pinterest.get(.make("BoardsResource", source: "/\(name)/boards/", handler: "[username]/boards",
            options: options(["username": name, "field_set_key": "profile_grid_item", "privacy_filter": "all",
                              "sort": "custom", "page_size": 50, "include_archived": true], bookmark), auth: true)) { Feed.boards($0) }
    }

    /// The pins of a board (pins inside a section show under their section instead).
    static func boardFeed(_ boardID: String, _ bookmark: String?) async throws -> Page<Pin> {
        try await pinterest.get(.make("BoardFeedResource", handler: "[username]/[slug]", options: options(
            ["board_id": boardID, "field_set_key": "react_grid_pin", "filter_section_pins": true, "page_size": 25], bookmark),
            auth: signedIn, canGuest: true), parse: { Feed.pins($0) })
    }

    static func boardSections(_ boardID: String) async throws -> [Section] {
        try await pinterest.get(.make("BoardSectionsResource", handler: "[username]/[slug]", options:
            ["board_id": boardID, "isPrefetch": false, "redux_normalize_feed": true, "page_size": 100], auth: true),
            parse: { Feed.sections($0) }).items
    }

    static func sectionFeed(_ sectionID: String, _ bookmark: String?) async throws -> Page<Pin> {
        try await pinterest.get(.make("BoardSectionPinsResource", handler: "[username]/[slug]", options: options(
            ["section_id": sectionID, "currentFilter": -1, "field_set_key": "react_grid_pin", "is_own_profile_pins": true,
             "redux_normalize_feed": true, "page_size": 25], bookmark), auth: true), parse: { Feed.pins($0) })
    }

    /// Pinterest's ideas for what else to save on a board.
    static func boardMoreIdeas(_ boardID: String, _ bookmark: String?) async throws -> Page<Pin> {
        try await pinterest.get(.make("BoardContentRecommendationResource", handler: "[username]/[slug]", options: options(
            ["type": "board", "id": boardID, "isPrefetch": false, "page_size": 25], bookmark), auth: true), parse: { Feed.pins($0) })
    }

    /// Everything you've saved.
    static func myPins(_ bookmark: String?) async throws -> Page<Pin> {
        let name = try await me()
        return try await pinterest.get(.make("UserPinsResource", source: "/\(name)/_saved/", handler: "[username]", options: options(
            ["username": name, "field_set_key": "grid_item", "is_own_profile_pins": true, "page_size": 25], bookmark),
            auth: true), parse: { Feed.pins($0) })
    }

    /// One pin in full (for multi-photo pins whose feed entry left pages out). Numeric ids only.
    static func pin(_ id: String) async throws -> Pin? {
        try await pinterest.get(.make("PinResource", source: "/pin/\(id)/", handler: "pin/[id]",
            options: ["id": id, "field_set_key": "detailed"], auth: signedIn, canGuest: true),
            parse: { d in (d as? JSON).map { [Pin($0)] } ?? [] }).items.first
    }

    // MARK: changing things (signed in)

    /// Returns the id of your new saved copy (to undo or move it), when Pinterest says.
    @discardableResult
    static func save(_ pinID: String, to boardID: String) async throws -> String? {
        try await pinterest.write(.make("RepinResource", action: "create", source: "/pin/\(pinID)/",
                                        options: ["pin_id": pinID, "board_id": boardID, "is_buyable_pin": false], auth: true))
    }

    /// Unsave a pin / take it off its board (removes your saved copy, not the original).
    static func deletePin(_ pinID: String) async throws {
        try await pinterest.write(.make("PinResource", action: "delete", options: ["id": pinID], auth: true))
    }

    static func movePin(_ pinID: String, to boardID: String) async throws {
        try await pinterest.write(.make("PinResource", action: "update", options: ["id": pinID, "board_id": boardID], auth: true))
    }

    /// Returns the new board.
    static func createBoard(_ name: String, secret: Bool) async throws -> Board {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw APIError.refused("Give the board a name.") }
        let id = try await pinterest.write(.make("BoardResource", action: "create",
            options: ["name": name, "description": "", "privacy": secret ? "secret" : "public"], auth: true))
        return Board(id: id ?? "", name: name, isSecret: secret)
    }

    /// Privacy is sent unchanged, so a rename never flips a secret board public.
    static func renameBoard(_ b: Board, to name: String) async throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw APIError.refused("Give the board a name.") }
        try await pinterest.write(.make("BoardResource", action: "update",
            options: ["board_id": b.id, "name": name, "privacy": b.isSecret ? "secret" : "public"], auth: true))
    }

    static func setBoardPrivacy(_ b: Board, secret: Bool) async throws {
        try await pinterest.write(.make("BoardResource", action: "update",
            options: ["board_id": b.id, "privacy": secret ? "secret" : "public", "name": b.name], auth: true))
    }

    static func deleteBoard(_ boardID: String) async throws {
        try await pinterest.write(.make("BoardResource", action: "delete", options: ["board_id": boardID], auth: true))
    }

    static func createSection(_ boardID: String, name: String) async throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw APIError.refused("Give the section a name.") }
        try await pinterest.write(.make("BoardSectionResource", action: "create",
            options: ["board_id": boardID, "initial_pins": [String](), "name": name, "name_source": 0], auth: true))
    }

    /// Pinterest keeps the pins: they move back onto the board.
    static func deleteSection(_ sectionID: String) async throws {
        try await pinterest.write(.make("BoardSectionEditResource", action: "delete", options: ["section_id": sectionID], auth: true))
    }
}

/// An error as the screen shows it.
func describe(_ error: Error) -> String {
    (error as? APIError)?.description ?? "Something went wrong. Pull down to try again."
}
