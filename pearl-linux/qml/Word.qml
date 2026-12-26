import QtQuick
import Pearl

// A word or a symbol you can press, with room around it.
Item {
    id: root
    property alias text: label.text
    property alias font: label.font
    property color color: Ink.white
    property string glyph
    property real glyphWidth: 17.17
    property real glyphHeight: 17.17
    property bool filled
    property string tip: text
    property real reach: 12
    signal pressed()

    implicitWidth: glyph ? glyphWidth : label.implicitWidth
    implicitHeight: glyph ? glyphHeight : label.implicitHeight
    Accessible.role: Accessible.Button
    Accessible.name: tip
    Accessible.onPressAction: root.pressed()
    activeFocusOnTab: true
    Keys.onReturnPressed: root.pressed()

    Text {
        id: label
        visible: root.glyph === ""
        font: Ink.act
        color: area.containsMouse && root.color == Ink.mute ? Ink.white : root.color
        Behavior on color { ColorAnimation { duration: 140 } }
        renderType: Text.NativeRendering
    }
    Glyph {
        visible: root.glyph !== ""
        width: root.glyphWidth; height: root.glyphHeight
        shape: root.glyph
        color: area.containsMouse && root.color == Ink.mute ? Ink.white : root.color
        filled: root.filled
    }
    Rectangle {
        visible: root.activeFocus && root.Window.active && focusByKey
        property bool focusByKey: root.focusReason === Qt.TabFocusReason || root.focusReason === Qt.BacktabFocusReason
        anchors.fill: parent; anchors.margins: -7
        radius: 6; color: "transparent"; border.color: Ink.faint
    }
    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -root.reach
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.pressed()
    }
    scale: area.pressed ? 0.94 : 1
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
}
