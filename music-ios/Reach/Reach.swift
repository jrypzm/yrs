// Pearl. The only lines that need Apple's widget code, kept apart so that it is opened only when there is a widget.
import WidgetKit

/// iOS finds "all my widgets" by asking who is calling. With TrollStore it may take Pearl for another app, so on iOS 15
/// the widget is also called by its own name. Where iOS doesn't have this, nothing happens.
private let byName: NSObject? = {
    let make = NSSelectorFromString("initForAvocadoIdentifier:inBundleIdentifier:")
    guard let k = NSClassFromString("CHSTimelineController") as? NSObject.Type, k.instancesRespond(to: make), k.instancesRespond(to: again),
          let raw = (k as AnyObject).perform(NSSelectorFromString("alloc"))?.takeUnretainedValue() as? NSObject else { return nil }
    return raw.perform(make, with: "pearl", with: "com.yrs.music.widget")?.takeRetainedValue() as? NSObject
}()
private let again = NSSelectorFromString("reloadTimelineWithReason:")
private let line = DispatchQueue(label: "pearl.reach", qos: .utility)

@_cdecl("pearl_reload") public func reload() {
    WidgetCenter.shared.reloadAllTimelines()
    line.async {
        guard let c = byName else { return }
        let answer = c.perform(again, with: "song")?.takeUnretainedValue()
        #if TRACE
        NSLog("pearl places: called by name, answer %@", String(describing: answer))
        #else
        _ = answer
        #endif
    }
}
