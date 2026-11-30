import QtQuick

// A labelled number. The value animates when it changes so the results screen
// can count up into place.
Item {
    id: tile
    property string label: ""
    property real value: 0
    property string suffix: ""
    property int decimals: 0
    property string sub: ""
    property color tone: theme.text
    property bool animate: false
    property real shown: value

    implicitWidth: Math.max(valueText.implicitWidth, labelText.implicitWidth, subText.implicitWidth)
    implicitHeight: col.implicitHeight

    onValueChanged: {
        if (animate) anim.restart();
        else shown = value;
    }
    NumberAnimation { id: anim; target: tile; property: "shown"; from: 0; to: tile.value
                      duration: 620; easing.type: Easing.OutCubic }

    Column {
        id: col
        spacing: 3
        SectionLabel { id: labelText; text: tile.label }
        Text {
            id: valueText
            text: tile.shown.toFixed(tile.decimals) + tile.suffix
            color: tile.tone
            font.family: theme.mono
            font.pixelSize: 30
            font.weight: Font.DemiBold
            renderType: Text.NativeRendering
        }
        Text {
            id: subText
            visible: tile.sub.length > 0
            text: tile.sub
            color: theme.dim
            font.family: theme.sans
            font.pixelSize: 11
            renderType: Text.NativeRendering
        }
    }
}
