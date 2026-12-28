// Pearl. The only line that needs Apple's widget code, kept apart so that it is opened only when there is a widget.
import WidgetKit

@_cdecl("pearl_reload") public func reload() { WidgetCenter.shared.reloadAllTimelines() }
