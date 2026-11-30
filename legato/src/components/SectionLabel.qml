import QtQuick

// The quiet uppercase caption that titles every block.
Text {
    property color tone: theme.dim
    color: tone
    font.family: theme.mono
    font.pixelSize: 10
    font.weight: Font.Medium
    font.letterSpacing: 1.6
    font.capitalization: Font.AllUppercase
    renderType: Text.NativeRendering
}
