import QtQuick
import QtQuick.Shapes
import Pearl

// Every symbol as a true shape, drawn at whatever size and scale the screen has: never a stretched picture.
Item {
    id: root
    property string shape
    property color color: Ink.white
    property bool filled
    readonly property real dpr: Screen.devicePixelRatio
    // lines that run straight along the pixels sit exactly on them
    function snap(v) { return Math.round(v * dpr) / dpr }
    function thick(v) { return Math.max(1, Math.round(v * dpr)) / dpr }

    component Bar: Rectangle { color: root.color; antialiasing: false }
    component Dot: Rectangle { color: root.color; radius: width / 2; antialiasing: true }

    Loader { anchors.fill: parent; sourceComponent: ({ plus: plus, grip: grip, min: min, max: max, more: more })[root.shape] ?? (root.shape ? line : null) }
    Component { id: plus; Item {
        readonly property real t: root.thick(1.8)
        Bar { x: root.snap((parent.width - parent.t) / 2); width: parent.t; height: root.snap(parent.height) }
        Bar { y: root.snap((parent.height - parent.t) / 2); width: root.snap(parent.width); height: parent.t } } }
    Component { id: grip; Item {
        readonly property real t: root.thick(1.4)
        Bar { width: root.snap(parent.width); height: parent.t }
        Bar { y: root.snap(parent.height - parent.t); width: root.snap(parent.width); height: parent.t } } }
    Component { id: min; Item { Bar { y: root.snap(parent.height / 2 - height / 2); width: root.snap(parent.width); height: root.thick(1.3) } } }
    Component { id: max; Item {
        readonly property real t: root.thick(1.3)
        readonly property real s: root.snap(parent ? parent.width : 11)
        Bar { width: parent.s; height: parent.t } Bar { y: parent.s - parent.t; width: parent.s; height: parent.t }
        Bar { width: parent.t; height: parent.s } Bar { x: parent.s - parent.t; width: parent.t; height: parent.s } } }
    Component { id: more; Item {
        readonly property real d: root.thick(3.5)
        Dot { y: root.snap((parent.height - height) / 2); width: parent.d; height: width }
        Dot { x: root.snap((parent.width - width) / 2); y: root.snap((parent.height - height) / 2); width: parent.d; height: width }
        Dot { x: root.snap(parent.width - width); y: root.snap((parent.height - height) / 2); width: parent.d; height: width } } }
    Component { id: line; Item {
        readonly property var it: ({
            down: [17.17, 10.3, 2, "M.707 .707L8.583 8.583L16.46 .707"],
            back: [10.3, 17.17, 2, "M9.29 .707L1.414 8.583L9.29 16.46"],
            check: [15, 11.4, 1.8, "M.65 5.3L5.4 10.05L14.35 .65"],
            close: [11, 11, 1.4, "M.6 .6L10.4 10.4M10.4 .6L.6 10.4"],
            heart: [17.17, 16.3, 2, "M8.58 14.61L2.2 8.24A4.12 4.12 0 0 1 8.04 2.4L8.58 2.95L9.13 2.4A4.12 4.12 0 0 1 14.96 8.24L8.58 14.61Z"]
        })[root.shape]
        readonly property real k: Math.min(width / it[0], height / it[1])
        Shape {
            x: (parent.width - parent.it[0] * parent.k) / 2; y: (parent.height - parent.it[1] * parent.k) / 2
            width: parent.it[0]; height: parent.it[1]
            scale: parent.k; transformOrigin: Item.TopLeft
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: root.color; strokeWidth: it[2]
                fillColor: root.shape === "heart" && root.filled ? root.color : "transparent"
                capStyle: ShapePath.FlatCap; joinStyle: ShapePath.MiterJoin; miterLimit: 10
                PathSvg { path: it[3] }
            }
        } } }
}
