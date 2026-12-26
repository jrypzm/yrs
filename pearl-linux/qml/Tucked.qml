import QtQuick
import Pearl

// A list under a header that moves with the scrolling: away going down, back going up.
ListView {
    id: list
    property Item head
    property real shift: 0
    property real last: 0
    topMargin: 64
    bottomMargin: 24
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    reuseItems: true
    currentIndex: -1
    keyNavigationEnabled: false
    cacheBuffer: 400
    maximumFlickVelocity: 6000
    onHeadChanged: if (head) head.parent = holder
    /** Scrolls just enough to see a row whole, below the header. */
    function reveal(row) {
        const y = originY + row * 64
        if (y < contentY + 64) contentY = y - 64
        else if (y + 64 > contentY + height) contentY = y + 64 - height
        shift = 0
    }
    function toTop() { cancelFlick(); contentY = originY - 64; shift = 0 }
    onContentYChanged: {
        const by = contentY - last
        last = contentY
        if (contentY <= originY - 64 + 1) shift = 0
        else if (Math.abs(by) < 2000) shift = Math.max(-64, Math.min(0, shift - by))
    }
    onMovementEnded: { contentY = Ink.snap(contentY, Screen.devicePixelRatio); if (shift !== 0 && shift !== -64) settle.start() }
    NumberAnimation { id: settle; target: list; property: "shift"; to: list.shift < -32 && list.contentY > 0 ? -64 : 0; duration: 160; easing.type: Easing.OutCubic }
    Item {
        id: holder
        // beside the list, not in it: a list hands the keyboard to its rows whenever they change
        parent: list.parent
        z: 5
        x: list.x; y: list.y + list.shift
        width: list.width; height: 64
        Rectangle { anchors.fill: parent; color: "black"; radius: win.round }
    }
    // a hint of where you are, only while it moves
    Rectangle {
        parent: list
        z: 6
        visible: list.contentHeight > list.height * 1.2
        anchors.right: parent.right; anchors.rightMargin: 5
        width: bar.containsMouse || bar.pressed ? 6 : 3; radius: width / 2
        height: Math.max(36, list.height * list.visibleArea.heightRatio)
        y: 8 + (list.height - 16 - height) * Math.max(0, Math.min(1, (list.contentY - list.originY + 64) / Math.max(1, list.contentHeight + 88 - list.height)))
        color: bar.pressed ? Ink.white : Ink.faint
        opacity: list.moving || bar.containsMouse || bar.pressed || wheel.running ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 260 } }
        Timer { id: wheel; interval: 700 }
        Connections { target: list; function onContentYChanged() { wheel.restart() } }
        MouseArea {
            id: bar
            anchors.fill: parent; anchors.margins: -6
            hoverEnabled: true
            property real from
            onPressed: (e) => from = e.y - 6
            onPositionChanged: (e) => {
                if (!pressed) return
                const y = mapToItem(list, 0, e.y).y - from - 8
                const span = list.height - 16 - parent.height
                list.contentY = list.originY - 64 + Math.max(0, Math.min(1, y / span)) * (list.contentHeight + 88 - list.height)
            }
        }
    }
}
