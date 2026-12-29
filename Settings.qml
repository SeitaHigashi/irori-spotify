pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

// Spotify's page in irori Settings: the Client ID and logging in (through the browser).
Column {
  id: root
  required property var api
  readonly property var st: api.state
  readonly property var t: api.theme
  readonly property color card: t?.card ?? "white"
  readonly property color onAccent: t?.onAccent ?? "white"
  width: parent?.width ?? 352
  topPadding: 8
  spacing: 8

  component Field: Rectangle {
    id: f
    property alias text: input.text
    property string placeholder
    property bool mono: false
    signal accepted()
    signal edited()
    signal finished()
    width: parent.width; height: 30; radius: root.t.radiusSm ?? 8
    color: root.card
    border.color: input.activeFocus ? root.t.accent : root.t.control ?? root.t.outline
    TextInput {
      id: input
      anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
      verticalAlignment: TextInput.AlignVCenter
      clip: true
      font.family: f.mono ? root.t.mono : root.t.font
      font.pixelSize: root.t.textMd
      color: root.t.fg
      selectByMouse: true
      onAccepted: f.accepted()
      onTextEdited: f.edited()
      onEditingFinished: f.finished()
      Text {
        visible: !input.text && !input.activeFocus
        anchors.verticalCenter: parent.verticalCenter
        text: f.placeholder
        font: input.font
        color: root.t.fgDim
      }
    }
    function focusIt() { input.forceActiveFocus(); }
  }
  component Button: Rectangle {
    id: b
    property string label
    property bool primary: false
    signal clicked()
    width: lbl.implicitWidth + 28; height: 30; radius: root.t.radiusSm ?? 8
    color: primary ? root.t.accent : root.t.subtle
    Text { id: lbl; anchors.centerIn: parent; text: b.label; font.family: root.t.font; font.pixelSize: root.t.textMd
      font.weight: b.primary ? Font.DemiBold : Font.Normal; color: b.primary ? root.onAccent : root.t.fg }
    MouseArea {
      id: press
      anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked()
      // irori's hover / press layer, where this irori has it.
      Component.onCompleted: if (root.api.feedback) root.api.feedback(press, { accent: () => b.primary })
    }
  }
  component Small: Text {
    textFormat: Text.PlainText
    width: parent.width
    wrapMode: Text.Wrap
    font.family: root.t.font
    font.pixelSize: root.t.textSm
    color: root.t.fgDim
  }

  Text { text: "Client ID"; font.family: root.t.font; font.pixelSize: root.t.textMd; font.weight: Font.Medium; color: root.t.fg }
  Field {
    id: cid
    mono: true
    placeholder: "From your app in the Spotify Developer Dashboard"
    text: root.st?.clientId ?? ""
    onFinished: if (text.trim() !== (root.st?.clientId ?? "")) root.api.set("clientId", text.trim())
  }
  Small {
    text: "Create an app at developer.spotify.com/dashboard, tick Web API, and add the redirect URI "
      + (root.st?.redirectUri ?? "") + ". Each person uses their own app (a Development Mode app allows 5 users)."
  }
  Item {
    width: parent.width
    height: 30
    Text {
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width - loginBtn.width - 8
      elide: Text.ElideRight
      textFormat: Text.PlainText; text: !root.st ? "" : root.st.loginStage === "waiting" ? "Waiting for the browser…"
        : root.st.loginStage === "exchanging" ? "Logging in…"
        : root.st.loggedIn ? "Logged in" + (root.st.userName ? " as " + root.st.userName : "") : "Not logged in"
      font.family: root.t.font; font.pixelSize: root.t.textMd; color: root.t.fg
    }
    Button {
      id: loginBtn
      anchors.right: parent.right
      label: root.st?.loginStage === "waiting" ? "Cancel" : root.st?.loggedIn ? "Log out" : "Log in"
      primary: !(root.st?.loggedIn ?? false) && root.st?.loginStage !== "waiting"
      onClicked: {
        if (cid.text.trim() !== root.st.clientId) root.api.set("clientId", cid.text.trim());
        if (root.st.loginStage === "waiting") root.st.cancelLogin();
        else if (root.st.loggedIn) root.st.logout();
        else Qt.callLater(() => root.st.login());
      }
    }
  }
  // Waiting: the browser normally comes back to the listener on 127.0.0.1. Without python3
  // (or if the browser didn't open) the address can be pasted here.
  Column {
    visible: root.st?.loginStage === "waiting"
    width: parent.width
    spacing: 6
    Small {
      text: root.st?.listenerMissing
        ? "After you agree, the browser shows a page that can't be reached. Copy its address and paste it here."
        : "Agree in the browser. If it didn't open, copy the login link; if it ends on a page that can't be reached, paste that address here."
    }
    Row {
      spacing: 8
      Button { label: "Copy login link"; onClicked: Quickshell.clipboardText = root.st.authUrl }
    }
    Field {
      placeholder: "http://127.0.0.1:8973/callback?code=…"
      mono: true
      onAccepted: root.st.finishLogin(text)
    }
  }
}
