import QtQuick

// Control Center tile "Spotify Connect": lit while Spotify plays anywhere, the device as subtitle.
// A click opens the panel on Devices. It exists only while the Control Center is open; it reads
// the player once when it appears.
Item {
  id: root
  required property var api
  readonly property var st: api.state

  readonly property int code: 0xF04C3   // speaker
  readonly property bool on: st?.playing ?? false
  readonly property string sub: !st ? "" : !st.loggedIn ? "Log in" : (st.deviceName || "No device")
  function toggle() {
    if (!st) return;
    st.tab = "Devices";
    api.openPanel("Spotify");
  }
  Component.onCompleted: if (st?.loggedIn) st.refreshPlayer()
}
