import QtQuick

// A calm rounded surface. Everything that is not the typing line lives on one
// of these. Rounding follows Hyprland when the theme reports it.
Rectangle {
    property bool elevated: false
    property bool outlined: true
    color: elevated ? theme.panelHi : theme.panel
    radius: theme.radius > 0 ? Math.min(theme.radius, 18) : 13
    border.width: outlined ? 1 : 0
    border.color: theme.borderSoft
    antialiasing: true
}
