import QtQuick

Rectangle {
    id: toast
    property string text: backend.toast
    property bool shown: false

    width: Math.min(toastText.implicitWidth + 36, 640)
    height: 42
    radius: 9
    color: "#1b1b21"
    border.width: 1
    border.color: theme.border
    opacity: shown ? 1 : 0
    visible: opacity > 0
    anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined

    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    Text {
        id: toastText
        width: Math.min(implicitWidth, 600)
        anchors.centerIn: parent
        text: toast.text
        color: theme.text
        font.family: theme.sans
        font.pixelSize: 12
        elide: Text.ElideMiddle
    }

    onTextChanged: {
        if (text.length > 0) {
            shown = true;
            hideTimer.restart();
        }
    }

    Timer {
        id: hideTimer
        interval: 3600
        onTriggered: toast.shown = false
    }
}
