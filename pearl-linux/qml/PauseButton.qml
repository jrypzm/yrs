import QtQuick
import QtQuick.Shapes
import Pearl

// Two bars that lean together into a triangle. One edge stands perfectly still while they do: the right one, or the
// left one when the button starts a line.
Item {
    id: root
    property real size: 36
    property bool fromLeft: false
    readonly property real u: size / 120
    readonly property real w: 93.5          // the triangle; the pause is 60 wide
    property real lean: app.playing ? 0 : 1
    Behavior on lean { NumberAnimation { duration: 220; easing.type: Easing.InOutCubic } }
    width: w * u; height: size
    Accessible.role: Accessible.Button
    Accessible.name: app.playing ? "Pause" : "Play"
    Accessible.onPressAction: app.toggle()

    function mix(a, b) { return a + (b - a) * lean }
    function corner(px, py, tx, ty) {
        const right = w - (fromLeft ? (w - 60) * (1 - lean) : 0)
        return Qt.point((right - mix(px, tx)) * u, (60 + mix(py, ty)) * u)
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        // as a triangle the halves reach into each other, so no line shows between them
        ShapePath {
            id: leftBar
            strokeColor: "transparent"; strokeWidth: -1; fillColor: Ink.white
            readonly property real i: root.w / 2 - 4
            PathPolyline { path: [root.corner(60, -60, 93.5, -54), root.corner(40, -60, leftBar.i, -54 * leftBar.i / 93.5), root.corner(40, 60, leftBar.i, 54 * leftBar.i / 93.5), root.corner(60, 60, 93.5, 54), root.corner(60, -60, 93.5, -54)] }
        }
        ShapePath {
            id: rightBar
            strokeColor: "transparent"; strokeWidth: -1; fillColor: Ink.white
            readonly property real i: root.w / 2 + 4
            PathPolyline { path: [root.corner(20, -60, rightBar.i, -54 * rightBar.i / 93.5), root.corner(0, -60, 0, 0), root.corner(0, 60, 0, 0), root.corner(20, 60, rightBar.i, 54 * rightBar.i / 93.5), root.corner(20, -60, rightBar.i, -54 * rightBar.i / 93.5)] }
        }
    }
    MouseArea { id: area; anchors.fill: parent; anchors.margins: -14; cursorShape: Qt.PointingHandCursor; onPressed: app.toggle() }
}
