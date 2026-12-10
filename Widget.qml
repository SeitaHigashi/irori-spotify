import QtQuick

// Right island: the Spotify mark alone; a click opens the panel (plugin.json "panel").
// Spotify's brand rules: the icon is at least 21px, monochrome (black here, white on the open
// accent fill), never recoloured or altered, with clear space of half its height around it.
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
    font.pixelSize: 21
    color: root.api.panelOpen ? "white" : "black"
  }
}
