import QtQuick

// Right island: the Spotify mark alone; a click opens the panel (plugin.json "panel").
// Spotify's brand rules: the icon is at least 21px, monochrome: white on a dark ground (a dark island, or
// the open accent fill in light mode; the dark-mode accent is a light tone), black otherwise, never recoloured or altered, with clear space of half its height around it.
Item {
  id: root
  required property var api

  implicitWidth: 41
  implicitHeight: 32

  Rectangle {
    anchors.centerIn: parent
    width: parent.width
    height: 28
    radius: 9
    color: root.api.panelOpen ? root.api.theme.accent : "transparent"
  }
  Text {
    anchors.centerIn: parent
    text: String.fromCodePoint(0xF04C7)   // nf-md-spotify
    font.family: root.api.theme.mono
    font.pixelSize: root.api.theme.iconXl
    color: root.api.panelOpen !== !!root.api.theme.dark ? "white" : "black"
  }
}
