import QtQuick
import Pearl

// Everything behind the three dots, and the details of a song.
Item {
    id: root
    property string kind            // "", menu, sort, settings, folders, song
    property string song
    property var facts: []
    visible: opacity > 0
    opacity: kind ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 150 } }
    property string last
    onKindChanged: { if (kind) last = kind; if (kind === "song") facts = app.details(song); flick.contentY = 0 }
    function details(path) { song = path; kind = "song" }

    Rectangle { anchors.fill: parent; color: "#A8000000"; radius: win.round }
    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onClicked: root.kind = ""; onWheel: {} }

    component Line: Item {
        property alias text: t.text
        property alias value: v.text
        property bool on: true
        property color color: Ink.white
        signal pressed()
        width: parent ? parent.width : 0; height: 46
        Rectangle { anchors { fill: parent; leftMargin: 8; rightMargin: 8 } radius: 9; color: m.containsMouse ? "#141416" : "transparent" }
        Text { id: t; x: 22; width: parent.width - 44 - v.width - 16; anchors.verticalCenter: parent.verticalCenter; font: Ink.body; color: parent.color; elide: Text.ElideMiddle; textFormat: Text.PlainText; renderType: Text.NativeRendering }
        Text { id: v; anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter } font: Ink.sub; color: parent.on ? Ink.white : Ink.mute; renderType: Text.NativeRendering }
        MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.pressed() }
        Accessible.role: Accessible.Button; Accessible.name: text + " " + value; Accessible.onPressAction: pressed()
    }
    component Title: Text { x: 22; topPadding: 12; bottomPadding: 10; font: Ink.caps; color: Ink.mute; renderType: Text.NativeRendering }

    Rectangle {
        id: card
        readonly property bool wide: root.last === "song"
        width: Math.min(root.width - 32, wide ? 500 : root.last === "menu" ? 300 : 400)
        height: Math.min(root.height - 48, flick.contentHeight + 16)
        anchors { right: wide ? undefined : parent.right; rightMargin: 28; top: wide ? undefined : parent.top; topMargin: 56; centerIn: wide ? parent : undefined }
        color: "black"; radius: 16; border.color: Ink.edge
        scale: root.kind ? 1 : 0.97; transformOrigin: Item.TopRight
        Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent }
        Flickable {
            id: flick
            anchors { fill: parent; margins: 1; topMargin: 8; bottomMargin: 8 }
            contentHeight: body.item ? body.item.height : 0
            clip: true; boundsBehavior: Flickable.StopAtBounds
            Loader { id: body; width: parent.width; sourceComponent: ({ menu: menu, sort: sort, settings: settings, folders: folders, song: songc })[root.last] ?? null }
        }
    }
    Component { id: menu
        Column {
            Line { text: app.songs.lovedOnly ? "All songs" : "Loved"; onPressed: { app.songs.lovedOnly = !app.songs.lovedOnly; win.pane = "songs"; root.kind = "" } }
            Line { text: "Sort by"; value: app.sort; on: false; onPressed: root.kind = "sort" }
            Line { text: "Full screen"; value: "F11"; on: false; onPressed: { root.kind = ""; win.full = true } }
            Line { text: "Mini player"; value: "Ctrl M"; on: false; onPressed: { root.kind = ""; win.mini() } }
            Line { text: "Folders"; onPressed: root.kind = "folders" }
            Line { text: "Settings"; onPressed: root.kind = "settings" }
        } }
    Component { id: sort
        Column {
            Title { text: "Sort songs by" }
            Repeater { model: ["Title", "Artist", "Album", "Length", "Date added"]
                Line { required property string modelData; text: modelData; color: app.sort === modelData ? app.accent : Ink.white; onPressed: app.sortBy(modelData)
                    value: app.sort !== modelData ? "" : modelData === "Date added" ? (app.backwards ? "Newest first" : "Oldest first") : modelData === "Length" ? (app.backwards ? "Longest first" : "Shortest first") : (app.backwards ? "Z to A" : "A to Z") } }
        } }
    Component { id: settings
        Column {
            Title { text: "Settings" }
            Line { text: "Colour from the cover"; value: app.coverColour ? "On" : "Off"; on: app.coverColour; onPressed: app.coverColour = !app.coverColour }
            Line { text: "Clean song names"; value: app.cleanNames ? "On" : "Off"; on: app.cleanNames; onPressed: app.cleanNames = !app.cleanNames }
            Line { text: "Look for new music"; value: app.scanning ? "Looking…" : "F5"; on: false; onPressed: app.rescan() }
            Title { text: "Keys" }
            Repeater { model: [["Play or pause", "Space"], ["Two seconds back or on", "← →"], ["Previous or next song", "Ctrl ← →"], ["Volume", "↑ ↓"], ["Search", "Just type"], ["Up next", "Ctrl U"], ["Love", "Ctrl L"]]
                Item { required property var modelData; width: parent.width; height: 32
                    Text { x: 22; anchors.verticalCenter: parent.verticalCenter; text: modelData[0]; font: Ink.sub; color: Ink.mute; renderType: Text.NativeRendering }
                    Text { anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter } text: modelData[1]; font: Ink.sub; color: Ink.mute; renderType: Text.NativeRendering } } }
            Item { width: 1; height: 8 }
        } }
    Component { id: folders
        Column {
            Title { text: "Folders" }
            Repeater { model: app.folders
                Line { required property string modelData; text: app.place(modelData); value: "Remove"; on: false; onPressed: app.removeFolder(modelData) } }
            Line { text: "Add a folder"; color: app.accent; onPressed: { root.kind = ""; win.chooseFolder() } }
        } }
    Component { id: songc
        Column {
            readonly property bool here: root.song === app.path
            topPadding: 16
            Row {
                x: 24; spacing: 18; width: parent.width - 48
                Image { width: 76; height: 76; readonly property int px: Math.round(76 * Screen.devicePixelRatio); sourceSize: Qt.size(px, px); source: Ink.cover(root.song, 9, Screen.devicePixelRatio) }
                Column { width: parent.width - 94; spacing: 5
                    Text { width: parent.width; wrapMode: Text.Wrap; text: app.nameOf(root.song); font.family: "Inter Display"; font.weight: Font.Bold; font.pixelSize: 21; font.letterSpacing: -0.4; lineHeight: 1.05; color: Ink.white; textFormat: Text.PlainText; renderType: Text.NativeRendering }
                    Text { width: parent.width; wrapMode: Text.Wrap; text: app.whoOf(root.song); font: Ink.sub; color: Ink.mute; textFormat: Text.PlainText; renderType: Text.NativeRendering } }
            }
            Row { x: 24; topPadding: 20; bottomPadding: 14; spacing: 26
                Word { visible: !here; text: "Play next"; onPressed: { app.pick(root.song, true); win.say("Plays next"); root.kind = "" } }
                Word { visible: !here; text: "Add to Up next"; onPressed: { app.pick(root.song); win.say("Added to Up next"); root.kind = "" } }
                Word { text: "Show the file"; color: Ink.mute; onPressed: { app.showFile(root.song); root.kind = "" } } }
            Repeater { model: root.facts
                Item { required property var modelData; width: parent.width; height: modelData.key ? value.height + 14 : 17
                    Rectangle { visible: !modelData.key; x: 24; y: 8; width: parent.width - 48; height: 1; color: Ink.hair }
                    Text { x: 24; y: 7; width: 110; text: modelData.key; font: Ink.sub; color: Ink.mute; elide: Text.ElideRight; renderType: Text.NativeRendering }
                    TextEdit { id: value; x: 146; y: 7; width: parent.width - 170; text: modelData.value; font: Ink.sub; color: Ink.white; wrapMode: Text.Wrap; readOnly: true; selectByMouse: true; selectionColor: Ink.faint; textFormat: TextEdit.PlainText; renderType: TextEdit.NativeRendering } } }
            Item { width: 1; height: 14 }
        } }
}
