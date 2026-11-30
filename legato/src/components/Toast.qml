import QtQuick

// A quiet confirmation that slides up from the bottom and fades on its own.
Item {
    id: toast
    anchors.fill: parent
    property string message: ""

    function show(text) {
        message = text;
        bubble.opacity = 1;
        bubble.y = toast.height - 58;
        hideTimer.restart();
    }

    Connections {
        target: backend
        function onToastChanged() {
            if (backend.toast && backend.toast.length > 0)
                toast.show(backend.toast);
        }
    }

    Timer { id: hideTimer; interval: 2600; onTriggered: { bubble.opacity = 0; bubble.y = toast.height - 44; } }

    Rectangle {
        id: bubble
        opacity: 0
        y: toast.height - 44
        anchors.horizontalCenter: parent.horizontalCenter
        width: label.implicitWidth + 36
        height: 38
        radius: 10
        color: theme.panelHi
        border.width: 1
        border.color: theme.border
        Behavior on opacity { NumberAnimation { duration: 240 } }
        Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

        Rectangle { width: 3; height: parent.height - 14; radius: 2; x: 8
                    anchors.verticalCenter: parent.verticalCenter; color: theme.accent }
        Text {
            id: label
            anchors.centerIn: parent
            text: toast.message
            color: theme.text
            font.family: theme.sans; font.pixelSize: 12
        }
    }
}
