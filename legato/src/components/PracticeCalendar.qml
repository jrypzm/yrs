import QtQuick

// A GitHub-style practice calendar: twelve weeks, coloured by focused minutes.
Item {
    id: cal
    property var minutesByDate: ({})   // "yyyy-MM-dd" -> minutes
    property int weeks: 12
    property real cell: 14
    property real gap: 4

    implicitWidth: weeks * (cell + gap) - gap
    implicitHeight: 7 * (cell + gap) - gap

    function iso(d) {
        var m = d.getMonth() + 1, day = d.getDate();
        return d.getFullYear() + "-" + (m < 10 ? "0" + m : m) + "-" + (day < 10 ? "0" + day : day);
    }
    function shade(min) {
        if (!min || min <= 0) return theme.track;
        var t = Math.min(1, min / 30);               // 30 min = full
        return Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.22 + 0.78 * t);
    }

    Row {
        spacing: cal.gap
        Repeater {
            model: cal.weeks
            Column {
                property int col: index
                spacing: cal.gap
                Repeater {
                    model: 7
                    Rectangle {
                        property var date: {
                            var today = new Date();
                            var dow = today.getDay();                   // 0=Sun
                            var offset = (cal.weeks - 1 - col) * 7 + (dow - index);
                            var d = new Date(today);
                            d.setDate(today.getDate() - offset);
                            return { d: d, future: offset < 0 };
                        }
                        width: cal.cell
                        height: cal.cell
                        radius: 3
                        visible: !date.future
                        color: cal.shade(cal.minutesByDate[cal.iso(date.d)])
                        border.width: 1
                        border.color: theme.borderSoft
                    }
                }
            }
        }
    }
}
