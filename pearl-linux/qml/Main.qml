import QtQuick
import Pearl
import QtQuick.Dialogs

Window {
    id: win
    visible: false
    title: app.name ? app.name + " – " + app.who : "Pearl"
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    minimumWidth: 340; minimumHeight: 98
    width: 1440; height: 860

    property string pane: "songs"           // songs, next, add
    property bool playerOpen: false         // the player as a page, in a narrow window
    property bool full: false
    readonly property bool tiny: height < 300
    readonly property bool wide: width >= 860 && !tiny
    readonly property bool filled: visibility === Window.Maximized || visibility === Window.FullScreen
    readonly property real round: filled ? 0 : 14
    property size before: Qt.size(1440, 860)

    // Maximised, the window takes the whole screen, the taskbar's place too. The taskbar belongs to the desktop and
    // stays below such a window, so when the mouse is pushed against the bottom edge the window makes way for it.
    property bool big: false
    property bool aside: false
    function shape() {
        settled.restart()
        app.shapeWindow(win, full || (big && !aside), big)
        agree.tries = agree.looks = 0
        agree.restart()
    }
    // Desktops answer late, and some take only one step at a time. So for a second after every change, whenever
    // the window turns out to have another shape than the one asked for, ask again.
    property bool small: false              // on its way to the mini player
    function insist() {
        const want = full || (big && !aside) ? Window.FullScreen : big ? Window.Maximized : Window.Windowed
        if (visibility === want || visibility === Window.Minimized || visibility === Window.Hidden) return true
        if (++agree.tries > 6) return true
        settled.restart()
        app.shapeWindow(win, want === Window.FullScreen, big)
        return false
    }
    Timer {
        id: agree
        property int tries: 0
        property int looks: 0
        interval: 100; repeat: true
        onRunningChanged: looks = 0
        onTriggered: {
            if (!win.insist()) { looks = 0; return }
            if (++looks === 3 && win.small) { win.small = false; win.width = 440; win.height = 98 }
            if (looks >= 8) stop()
        }
    }
    function zoom() { aside = false; big = !big; shape() }
    // changes in this time are our own; where the mouse went meanwhile counts afterwards
    Timer { id: settled; interval: 500; onTriggered: win.edge() }
    Timer { id: push; interval: 120; onTriggered: { win.aside = true; win.shape() } }
    property real mouseY: 0
    function edge() {
        if (!big || full || settled.running) { push.stop(); return }
        if (aside) { if (mouseY < height - 60) { aside = false; shape() } }
        else if (mouseY < height - 2) push.stop()
        else if (!push.running) push.start()
    }
    Connections {
        target: app
        function onPointer(y) { win.mouseY = y; win.edge() }
    }
    function mini() {
        if (tiny) { width = before.width; height = before.height; return }
        small = true
        if (visibility === Window.Windowed && !agree.running) before = Qt.size(width, height)
        full = big = aside = false
        shape()
    }
    function chooseFolder() { folder.open() }
    function say(text) { toast.text = text; toastAway.restart() }

    // whatever had the keyboard is out of sight now
    onFullChanged: { shape(); keys() }
    onPaneChanged: if (pane !== "add") keys()
    onPlayerOpenChanged: keys()
    onTinyChanged: keys()
    function keys() { ground.forceActiveFocus() }
    Component.onCompleted: {
        const s = app.recall("window", Qt.size(0, 0))
        width = s.width > 0 ? s.width : Math.min(1440, Screen.desktopAvailableWidth * 0.86)
        height = s.height > 0 ? s.height : Math.min(860, Screen.desktopAvailableHeight * 0.86)
        before = tiny ? app.recall("before", before) : Qt.size(width, height)
        visible = true
        app.watch(win)
        if (String(app.recall("maximised", false)) === "true") { big = true; shape() }
    }
    // once the desktop has given the window its real size
    Timer { interval: 160; running: true; onTriggered: songs.showPlaying() }
    onClosing: {
        app.remember("maximised", big)
        if (visibility === Window.Windowed) app.remember("window", Qt.size(width, height))
        app.remember("before", before)
    }
    onVisibilityChanged: (v) => {
        app.visible = v !== Window.Minimized && v !== Window.Hidden
        if (settled.running || !visible) return
        // the desktop itself maximised it, or put it back
        if (v === Window.Maximized && !big) { big = true; aside = false; shape() }
        else if (v === Window.Windowed && (big || full)) { big = aside = false; full = false }
    }
    Connections {
        target: app
        function onSay(text) { win.say(text) }
        function onRaise() { win.shape(); win.raise(); win.requestActivate() }
    }
    FolderDialog { id: folder; title: "Choose a folder with music"; onAccepted: app.addFolder(selectedFolder) }

    Rectangle {
        id: ground
        anchors.fill: parent
        color: "black"
        radius: win.round
        border.width: win.filled ? 0 : 1; border.color: Ink.edge

        focus: true
        Keys.onPressed: (e) => {
            const ctrl = e.modifiers & Qt.ControlModifier
            e.accepted = true
            // a key held down is one press, except where going on makes sense
            if (e.isAutoRepeat && ![Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(e.key)) return
            if (sheet.kind && e.key !== Qt.Key_Escape && e.key !== Qt.Key_Space) { e.accepted = false; return }
            if (e.key === Qt.Key_Space && !ctrl) app.toggle()
            else if (e.key === Qt.Key_Left) ctrl ? app.previous() : app.jump(-2)
            else if (e.key === Qt.Key_Right) ctrl ? app.next() : app.jump(2)
            else if (e.key === Qt.Key_Up) { app.volume += 5; win.say("Volume " + app.volume) }
            else if (e.key === Qt.Key_Down) { app.volume -= 5; win.say("Volume " + app.volume) }
            else if (e.key === Qt.Key_F11) win.full = !win.full
            else if (e.key === Qt.Key_F5) { app.rescan(); win.say("Looking for new music") }
            else if (e.key === Qt.Key_Escape) win.back()
            else if (ctrl && e.key === Qt.Key_F) win.search("")
            else if (ctrl && e.key === Qt.Key_M) win.mini()
            else if (ctrl && e.key === Qt.Key_U) win.pane = win.pane === "songs" ? "next" : "songs"
            else if ((ctrl || win.full) && e.key === Qt.Key_L) app.love(app.path)
            else if (ctrl && (e.key === Qt.Key_Q || e.key === Qt.Key_W)) win.close()
            else if (!ctrl && !(e.modifiers & (Qt.AltModifier | Qt.MetaModifier)) && e.text.length === 1 && e.text > " " && !win.full && !win.tiny) win.search(e.text === "/" ? "" : e.text)
            else e.accepted = false
        }

        PlayerPane {
            id: player
            visible: !win.tiny && (win.wide || win.playerOpen)
            page: !win.wide
            pane: win.pane
            z: page ? 3 : 0
            width: win.wide ? Ink.snap(Math.min(516, Math.max(360, parent.width * 0.36)), Screen.devicePixelRatio) : parent.width
            height: parent.height
            onNext: { win.pane = win.pane === "songs" ? "next" : win.wide ? "songs" : "next"; win.playerOpen = false }
            onClose: win.playerOpen = false
            Rectangle { visible: parent.page; anchors.fill: parent; z: -1; color: "black"; radius: win.round; MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: {} } }
        }
        Item {
            id: right
            visible: !win.tiny
            anchors { left: win.wide ? player.right : parent.left; right: parent.right; top: parent.top; bottom: parent.bottom; bottomMargin: win.wide ? 0 : strip.height; margins: win.filled ? 0 : 1 }
            clip: true
            SongsPane { id: songs; anchors.fill: parent; visible: win.pane === "songs"; onMore: sheet.kind = "menu"; onDetails: (p) => sheet.details(p); onLeave: win.keys() }
            NextPane { anchors.fill: parent; visible: win.pane === "next"; onAdd: win.pane = "add"; onClose: win.pane = "songs"; onDetails: (p) => sheet.details(p) }
            AddPane { anchors.fill: parent; visible: win.pane === "add"; onClose: win.pane = "next" }
        }
        Strip {
            id: strip
            visible: !win.wide && !win.playerOpen
            alone: win.tiny
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: win.filled ? 0 : 1 }
            height: win.tiny ? parent.height - 2 : 86
            onOpen: win.playerOpen = true
        }
        Loader { anchors.fill: parent; active: win.full; z: 8; sourceComponent: Full {} }
        Sheet { id: sheet; anchors.fill: parent; z: 9; onKindChanged: if (!kind) win.keys() }

        Rectangle {
            id: toast
            property string text
            z: 10
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: win.tiny ? 28 : 40 }
            width: said.width + 34; height: 40; radius: 12; color: "#0B0B0C"; border.color: Ink.edge
            opacity: toastAway.running ? 1 : 0; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            Text { id: said; anchors.centerIn: parent; text: toast.text; font: Ink.sub; color: Ink.white; textFormat: Text.PlainText; renderType: Text.NativeRendering }
            Timer { id: toastAway; interval: 1800 }
        }
        Rectangle { anchors.fill: parent; z: 11; radius: win.round; color: "transparent"; border.width: 2; border.color: app.accent; visible: drop.containsDrag }
        DropArea { id: drop; anchors.fill: parent; keys: ["text/uri-list"]; onDropped: (e) => { app.open(e.urls); e.accept() } }

        // the window has no frame of its own, so its edges are drawn and pulled here
        Repeater {
            model: win.filled ? [] : [[Qt.LeftEdge, Qt.SizeHorCursor], [Qt.RightEdge, Qt.SizeHorCursor], [Qt.TopEdge, Qt.SizeVerCursor], [Qt.BottomEdge, Qt.SizeVerCursor],
                [Qt.LeftEdge | Qt.TopEdge, Qt.SizeFDiagCursor], [Qt.RightEdge | Qt.BottomEdge, Qt.SizeFDiagCursor], [Qt.RightEdge | Qt.TopEdge, Qt.SizeBDiagCursor], [Qt.LeftEdge | Qt.BottomEdge, Qt.SizeBDiagCursor]]
            MouseArea {
                required property var modelData
                readonly property int e: modelData[0]
                readonly property bool corner: modelData[1] === Qt.SizeFDiagCursor || modelData[1] === Qt.SizeBDiagCursor
                readonly property real t: corner ? 14 : 5
                z: corner ? 21 : 20
                x: e & Qt.RightEdge ? ground.width - t : 0
                y: e & Qt.BottomEdge ? ground.height - t : 0
                width: e & (Qt.LeftEdge | Qt.RightEdge) ? t : ground.width
                height: e & (Qt.TopEdge | Qt.BottomEdge) ? t : ground.height
                cursorShape: modelData[1]
                onPressed: app.resizeWindow(win, e)
            }
        }
    }
    function search(first) { if (full || tiny) return; sheet.kind = ""; pane = "songs"; playerOpen = false; songs.search(first) }
    function back() {
        if (sheet.kind) sheet.kind = ""
        else if (full) full = false
        else if (playerOpen) playerOpen = false
        else if (pane === "add") pane = "next"
        else if (pane === "next") pane = "songs"
        else if (songs.typing) songs.endSearch()
        else if (app.songs.lovedOnly) app.songs.lovedOnly = false
        else if (tiny) mini()
    }
}
