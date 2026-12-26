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

    function zoom() { visibility === Window.Maximized ? showNormal() : showMaximized() }
    function mini() {
        if (tiny) { width = before.width; height = before.height; return }
        if (visibility !== Window.Windowed) showNormal()
        else before = Qt.size(width, height)
        width = 440; height = 98
    }
    function chooseFolder() { folder.open() }
    function say(text) { toast.text = text; toastAway.restart() }

    onFullChanged: full ? showFullScreen() : showNormal()
    Component.onCompleted: {
        const s = app.recall("window", Qt.size(0, 0))
        width = s.width > 0 ? s.width : Math.min(1440, Screen.desktopAvailableWidth * 0.86)
        height = s.height > 0 ? s.height : Math.min(860, Screen.desktopAvailableHeight * 0.86)
        before = tiny ? app.recall("before", before) : Qt.size(width, height)
        visible = true
        if (app.recall("maximised", false)) showMaximized()
    }
    // once the desktop has given the window its real size
    Timer { interval: 160; running: true; onTriggered: songs.showPlaying() }
    onClosing: {
        app.remember("maximised", visibility === Window.Maximized)
        if (visibility === Window.Windowed) app.remember("window", Qt.size(width, height))
        app.remember("before", before)
    }
    onVisibilityChanged: (v) => app.visible = v !== Window.Minimized && v !== Window.Hidden
    Connections {
        target: app
        function onSay(text) { win.say(text) }
        function onRaise() { win.show(); win.raise(); win.requestActivate() }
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
            else if (ctrl && e.key === Qt.Key_L) app.love(app.path)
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
            width: win.wide ? Math.min(516, Math.max(360, parent.width * 0.36)) : parent.width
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
            SongsPane { id: songs; anchors.fill: parent; visible: win.pane === "songs"; onMore: sheet.kind = "menu"; onDetails: (p) => sheet.details(p) }
            NextPane { anchors.fill: parent; visible: win.pane === "next"; onAdd: win.pane = "add"; onClose: win.pane = "songs"; onDetails: (p) => sheet.details(p) }
            AddPane { anchors.fill: parent; visible: win.pane === "add"; onClose: { win.pane = "next"; ground.forceActiveFocus() } }
        }
        Strip {
            id: strip
            visible: !win.wide && !win.playerOpen
            alone: win.tiny
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: win.filled ? 0 : 1 }
            height: win.tiny ? parent.height - 2 : 86
            onOpen: win.playerOpen = true
        }
        Loader { anchors.fill: parent; active: win.full; z: 8; sourceComponent: Full { onClose: win.full = false } }
        Sheet { id: sheet; anchors.fill: parent; z: 9 }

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
    function search(first) { sheet.kind = ""; pane = "songs"; playerOpen = false; songs.search(first) }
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
