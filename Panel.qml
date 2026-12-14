pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

// The Spotify panel under the right island: the current track and its controls, then tabs for
// Queue, Playlists, Search and Devices. The gear (or no login yet) shows the settings instead.
// It exists only while open; opening it reads the player and the current tab once.
Column {
  id: root
  required property var api
  readonly property var st: api.state
  readonly property var t: api.theme
  // Colour mode: irori's theme tokens where this irori has them (fixed light values on older ones).
  function ink(a) { return t?.ink ? t.ink(a) : Qt.rgba(0, 0, 0, a); }
  readonly property color card: t?.card ?? "white"
  readonly property color onAccent: t?.onAccent ?? "white"
  readonly property bool setup: !st || !st.loggedIn || st.settingsOpen
  width: 352
  spacing: 12

  Component.onCompleted: st?.setPanelOpen(api.active)
  Component.onDestruction: st?.setPanelOpen(false)
  Connections {
    target: root.api
    function onActiveChanged() { root.st?.setPanelOpen(root.api.active); }
  }
  // Progress: once a second while open and playing.
  Timer {
    running: root.api.active && (root.st?.playing ?? false)
    interval: 1000
    repeat: true
    triggeredOnStart: true
    onTriggered: root.st.tick()
  }

  component Icon: Text {
    property int code
    text: String.fromCodePoint(code)
    font.family: root.t.mono
    font.pixelSize: root.t.iconLg
    color: root.t.fg
  }
  component IconButton: Rectangle {
    id: ib
    property int code
    property int size: 32
    property int iconSize: root.t.iconLg
    property color ink: root.t.fg
    property bool active: true
    signal clicked()
    width: size; height: size; radius: size / 2 > 16 ? size / 2 : 9
    color: hover.containsMouse && active ? root.t.subtle : "transparent"
    opacity: active ? 1 : 0.35
    Icon { anchors.centerIn: parent; code: ib.code; color: ib.ink; font.pixelSize: ib.iconSize }
    MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (ib.active) ib.clicked() }
  }
  component Field: Rectangle {
    id: f
    property alias text: input.text
    property string placeholder
    property bool mono: false
    signal accepted()
    signal edited()
    signal finished()
    width: parent.width; height: 30; radius: 8
    color: root.card
    border.color: input.activeFocus ? root.t.accent : root.t.outline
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
    width: lbl.implicitWidth + 28; height: 30; radius: 8
    color: primary ? root.t.accent : root.t.subtle
    Text { id: lbl; anchors.centerIn: parent; text: b.label; font.family: root.t.font; font.pixelSize: root.t.textMd
      font.weight: b.primary ? Font.DemiBold : Font.Normal; color: b.primary ? root.onAccent : root.t.fg }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
  }
  component Small: Text {
    width: parent.width
    wrapMode: Text.Wrap
    font.family: root.t.font
    font.pixelSize: root.t.textSm
    color: root.t.fgDim
  }

  // ---- Header ----
  Item {
    width: parent.width
    height: 24
    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: root.setup ? "Spotify · Settings" : "Spotify"
      font.family: root.t.font; font.pixelSize: root.t.textLg; font.weight: Font.DemiBold; color: root.t.fg
    }
    IconButton {
      visible: root.st?.loggedIn ?? false
      anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
      size: 24; iconSize: root.t.iconMd
      code: root.st?.settingsOpen ? 0xF0156 : 0xF0493   // close / cog
      onClicked: root.st.settingsOpen = !root.st.settingsOpen
    }
  }

  // ---- Settings ----
  Column {
    visible: root.setup
    width: parent.width
    spacing: 8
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
        text: !root.st ? "" : root.st.loginStage === "waiting" ? "Waiting for the browser…"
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

  // ---- Now playing ----
  Column {
    visible: !root.setup
    width: parent.width
    spacing: 10

    Row {
      width: parent.width
      spacing: 12
      Rectangle {
        width: 56; height: 56; radius: 10
        color: root.t.subtle
        clip: true
        Image {
          anchors.fill: parent
          source: root.st?.artUrl ?? ""
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          sourceSize.width: 112; sourceSize.height: 112
        }
      }
      Column {
        width: parent.width - 56 - 32 - 2 * parent.spacing
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Text {
          width: parent.width; elide: Text.ElideRight
          text: root.st?.title || "Nothing playing"
          font.family: root.t.font; font.pixelSize: root.t.textLg; font.weight: Font.DemiBold; color: root.t.fg
        }
        Text {
          width: parent.width; elide: Text.ElideRight
          text: [root.st?.artist ?? "", root.st?.deviceName ? "on " + root.st.deviceName : ""].filter(x => x).join(" · ")
          font.family: root.t.font; font.pixelSize: root.t.textSm; color: root.t.fgDim
        }
      }
      IconButton {
        anchors.verticalCenter: parent.verticalCenter
        active: (root.st?.trackUri ?? "").startsWith("spotify:track:")
        code: root.st?.liked ? 0xF02D1 : 0xF02D5   // heart / heart-outline
        ink: root.st?.liked ? root.t.accent : root.t.fg
        onClicked: root.st.toggleLike()
      }
    }

    // Progress (click to seek)
    Row {
      width: parent.width
      spacing: 8
      Text { id: pos; anchors.verticalCenter: parent.verticalCenter; text: root.time(root.st?.position ?? 0)
        font.family: root.t.mono; font.pixelSize: root.t.textXs; color: root.t.fgDim }
      Item {
        width: parent.width - pos.width - len.width - 2 * parent.spacing
        height: 12
        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width; height: 4; radius: 2
          color: root.ink(0.1)
          Rectangle {
            width: root.st && root.st.length > 0 ? parent.width * Math.min(1, root.st.position / root.st.length) : 0
            height: parent.height; radius: 2
            color: root.t.accent
          }
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: mouse => { if (root.st?.length > 0) root.st.seek(mouse.x / width * root.st.length); }
        }
      }
      Text { id: len; anchors.verticalCenter: parent.verticalCenter; text: root.time(root.st?.length ?? 0)
        font.family: root.t.mono; font.pixelSize: root.t.textXs; color: root.t.fgDim }
    }

    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: 10
      IconButton { anchors.verticalCenter: parent.verticalCenter; code: 0xF049D; iconSize: root.t.iconMd   // shuffle
        ink: root.st?.shuffle ? root.t.accent : root.t.fgDim; onClicked: root.st.toggleShuffle() }
      IconButton { anchors.verticalCenter: parent.verticalCenter; code: 0xF04AE; iconSize: root.t.iconXl; onClicked: root.st.previous() }
      Rectangle {
        width: 44; height: 44; radius: 22
        color: root.t.accent
        Icon { anchors.centerIn: parent; code: root.st?.playing ? 0xF03E4 : 0xF040A; color: root.onAccent; font.pixelSize: root.t.iconXl }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.st.togglePlay() }
      }
      IconButton { anchors.verticalCenter: parent.verticalCenter; code: 0xF04AD; iconSize: root.t.iconXl; onClicked: root.st.next() }
      IconButton { anchors.verticalCenter: parent.verticalCenter; iconSize: root.t.iconMd
        code: root.st?.repeat === "track" ? 0xF0458 : 0xF0456   // repeat-once / repeat
        ink: root.st?.repeat !== "off" ? root.t.accent : root.t.fgDim; onClicked: root.st.cycleRepeat() }
    }

    // Tabs
    Rectangle {
      width: parent.width; height: 32; radius: 9
      color: root.t.subtle
      Row {
        anchors.fill: parent; anchors.margins: 3
        Repeater {
          model: ["Queue", "Playlists", "Search", "Devices"]
          Rectangle {
            id: tabBtn
            required property string modelData
            readonly property bool on: root.st?.tab === modelData
            width: parent.width / 4; height: parent.height; radius: 7
            color: on ? root.card : "transparent"
            Text { anchors.centerIn: parent; text: tabBtn.modelData; font.family: root.t.font; font.pixelSize: root.t.textSm
              font.weight: Font.Medium; color: tabBtn.on ? root.t.fg : root.t.fgDim }
            MouseArea {
              anchors.fill: parent; cursorShape: Qt.PointingHandCursor
              onClicked: { root.st.setTab(tabBtn.modelData); if (tabBtn.modelData === "Search") search.focusIt(); }
            }
          }
        }
      }
    }

    Field {
      id: search
      visible: root.st?.tab === "Search"
      placeholder: "Search songs, albums, playlists"
      text: root.st?.query ?? ""
      onEdited: root.st.search(text)
      onAccepted: root.st.runSearch()
    }

    ListView {
      id: list
      width: parent.width
      height: Math.min(contentHeight, 5 * 46)
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      model: root.rows
      delegate: Rectangle {
        id: row
        required property var modelData
        width: list.width; height: 46; radius: 8
        color: modelData.current ? root.t.subtle : rowHover.containsMouse && modelData.act ? root.ink(0.04) : "transparent"
        Row {
          anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
          spacing: 10
          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 30; height: 30; radius: row.modelData.icon ? 15 : 6
            color: root.ink(0.08)
            clip: true
            Image { anchors.fill: parent; visible: !!row.modelData.image; source: row.modelData.image ?? ""
              fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 60; sourceSize.height: 60 }
            Icon { anchors.centerIn: parent; visible: !!row.modelData.icon; code: row.modelData.icon ?? 0; font.pixelSize: root.t.iconLg }
          }
          Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 40 - tag.width - parent.spacing
            spacing: 1
            Text { width: parent.width; elide: Text.ElideRight; text: row.modelData.name ?? ""
              font.family: root.t.font; font.pixelSize: root.t.textMd; font.weight: Font.Medium; color: root.t.fg }
            Text { width: parent.width; elide: Text.ElideRight; text: row.modelData.sub ?? ""; visible: text !== ""
              font.family: root.t.font; font.pixelSize: root.t.textSm; color: root.t.fgDim }
          }
          Text { id: tag; anchors.verticalCenter: parent.verticalCenter; text: row.modelData.current ? "Playing" : ""
            font.family: root.t.font; font.pixelSize: root.t.textSm; color: root.t.accent }
        }
        MouseArea {
          id: rowHover
          anchors.fill: parent; hoverEnabled: true
          enabled: !!row.modelData.act
          cursorShape: Qt.PointingHandCursor
          onClicked: row.modelData.act()
        }
      }
    }
    Small {
      visible: root.rows.length === 0
      horizontalAlignment: Text.AlignHCenter
      text: !root.st ? "" : root.st.tab === "Queue" ? "The queue is empty."
        : root.st.tab === "Search" ? (root.st.query.trim() ? "No results." : "")
        : root.st.tab === "Devices" ? "No devices. Open Spotify on a computer, phone or speaker."
        : "No playlists."
    }
  }

  // ---- Status ----
  Small {
    visible: text !== ""
    color: root.t?.danger ?? "#B3261E"
    text: !root.st ? "" : root.st.premiumMissing ? "Spotify Premium is required to control playback."
      : root.st.offline ? "Can't reach Spotify. Check the network."
      : root.st.error
  }

  function time(sec) {
    const v = Math.max(0, Math.floor(sec));
    return Math.floor(v / 60) + ":" + String(v % 60).padStart(2, "0");
  }

  // Rows of the current tab: { name, sub, image | icon, current, act }.
  readonly property var rows: {
    const s = st;
    if (!s) return [];
    if (s.tab === "Queue")
      return s.queue.map(q => ({ name: q.name, sub: (q.artists ?? (q.show ? [q.show] : [])).map(a => a.name).join(", "),
        image: ((q.album?.images ?? q.images ?? [])[0]?.url ?? "") }));
    if (s.tab === "Playlists") {
      const liked = s.likedSongsUri();
      return (liked ? [{ name: "Liked Songs", sub: "Your saved songs", icon: 0xF02D1, act: () => s.play({ uri: liked }) }] : [])
        .concat(s.playlists.map(p => ({ name: p.name, sub: p.sub, image: p.image, icon: p.image ? 0 : 0xF0CB8, act: () => s.play(p) })));
    }
    if (s.tab === "Search")
      return s.results.map(r => ({ name: r.name, sub: r.sub, image: r.image, icon: r.image ? 0 : 0xF0387, act: () => s.play(r) }));
    const kinds = { Computer: 0xF0322, Smartphone: 0xF011C, Speaker: 0xF04C3, TV: 0xF0502 };
    return s.devices.map(d => ({ name: d.name, sub: d.type + (d.volume_percent !== null && d.volume_percent !== undefined ? " · " + d.volume_percent + "%" : ""),
      icon: kinds[d.type] ?? 0xF04C3, current: d.is_active, act: d.is_active ? null : () => s.transfer(d.id) }));
  }
}
