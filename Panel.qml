pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

// The Spotify panel under the right island (widget grid 1x5): the current track and its controls, then tabs for
// Queue, Playlists, Search and Devices. The gear opens its page in irori Settings (Client ID, login).
// It exists only while open; opening it reads the player and the current tab once. The host gives it the widget's
// width and height; the tab list scrolls inside the panel.
Column {
  id: root
  required property var api
  readonly property var st: api.state
  readonly property var t: api.theme
  // Colour mode: irori's theme tokens where this irori has them (fixed light values on older ones).
  function ink(a) { return t?.ink ? t.ink(a) : Qt.rgba(0, 0, 0, a); }
  readonly property color card: t?.card ?? "white"
  readonly property color onAccent: t?.onAccent ?? "white"
  readonly property bool setup: !st || !st.loggedIn
  spacing: 12
  // Height of the other visible children plus the spacing before `skip`.
  function restHeight(skip) {
    let h = 0;
    for (let i = 0; i < children.length; i++) {
      const c = children[i];
      if (c !== skip && c.visible && c.height > 0) h += c.height + spacing;
    }
    return h;
  }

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
    property var tip   // string, or a function for wording that follows state
    signal clicked()
    width: size; height: size; radius: size / 2 > 16 ? size / 2 : root.t.radiusSm ?? 9
    color: !root.api.feedback && hover.containsMouse && active ? root.t.subtle : "transparent"
    opacity: active ? 1 : 0.35
    Icon { anchors.centerIn: parent; code: ib.code; color: ib.ink; font.pixelSize: ib.iconSize }
    MouseArea {
      id: hover
      anchors.fill: parent; hoverEnabled: true; enabled: ib.active; cursorShape: Qt.PointingHandCursor; onClicked: ib.clicked()
      Component.onCompleted: if (root.api.feedback) root.api.feedback(hover, { tip: ib.tip })
    }
  }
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

  // ---- Header ----
  Item {
    width: parent.width
    height: 24
    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: "Spotify"
      font.family: root.t.font; font.pixelSize: root.t.textLg; font.weight: Font.DemiBold; color: root.t.fg
    }
    IconButton {
      visible: root.st?.loggedIn ?? false
      anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
      size: 24; iconSize: root.t.iconMd
      code: 0xF0493   // cog
      tip: "Settings"
      onClicked: root.api.openSettings()
    }
  }

  // ---- Not logged in ----
  Column {
    visible: root.setup
    width: parent.width
    spacing: 8
    Small { text: "Log in to Spotify on its page in irori Settings." }
    Button { label: "Open settings"; primary: true; onClicked: root.api.openSettings() }
  }

  // ---- Now playing ----
  Column {
    id: nowPlaying
    visible: !root.setup
    width: parent.width
    spacing: 10
    // Height of the other visible children plus the spacing before `skip`.
    function restHeight(skip) {
      let h = 0;
      for (let i = 0; i < children.length; i++) {
        const c = children[i];
        if (c !== skip && c.visible && c.height > 0) h += c.height + spacing;
      }
      return h;
    }

    Row {
      width: parent.width
      spacing: 12
      Rectangle {
        width: 56; height: 56; radius: root.t.radiusMd ?? 10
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
          textFormat: Text.PlainText; text: root.st?.title || "Nothing playing"
          font.family: root.t.font; font.pixelSize: root.t.textLg; font.weight: Font.DemiBold; color: root.t.fg
        }
        Text {
          width: parent.width; elide: Text.ElideRight
          textFormat: Text.PlainText; text: [root.st?.artist ?? "", root.st?.deviceName ? "on " + root.st.deviceName : ""].filter(x => x).join(" · ")
          font.family: root.t.font; font.pixelSize: root.t.textSm; color: root.t.fgDim
        }
      }
      IconButton {
        anchors.verticalCenter: parent.verticalCenter
        active: (root.st?.trackUri ?? "").startsWith("spotify:track:")
        code: root.st?.liked ? 0xF02D1 : 0xF02D5   // heart / heart-outline
        ink: root.st?.liked ? root.t.accent : root.t.fg
        onClicked: root.st.toggleLike()
        tip: () => root.st?.liked ? "Remove from Liked Songs" : "Save to Liked Songs"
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
          // irori's Tab ring: ← → seek 5 s, Enter / Space do nothing.
          readonly property bool noClick: true
          function step(d) { if (root.st?.length > 0) root.st.seek(Math.max(0, Math.min(root.st.length, root.st.position + 5 * d))); return false; }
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
        ink: root.st?.shuffle ? root.t.accent : root.t.fgDim; onClicked: root.st.toggleShuffle(); tip: () => root.st?.shuffle ? "Shuffle: on" : "Shuffle: off" }
      IconButton { anchors.verticalCenter: parent.verticalCenter; code: 0xF04AE; iconSize: root.t.iconXl; onClicked: root.st.previous(); tip: "Previous" }
      Rectangle {
        width: 44; height: 44; radius: 22
        color: root.t.accent
        Icon { anchors.centerIn: parent; code: root.st?.playing ? 0xF03E4 : 0xF040A; color: root.onAccent; font.pixelSize: root.t.iconXl }
        MouseArea {
          id: playHit
          anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.st.togglePlay()
          Component.onCompleted: if (root.api.feedback) root.api.feedback(playHit, { accent: true, tip: "Play / Pause" })
        }
      }
      IconButton { anchors.verticalCenter: parent.verticalCenter; code: 0xF04AD; iconSize: root.t.iconXl; onClicked: root.st.next(); tip: "Next" }
      IconButton { anchors.verticalCenter: parent.verticalCenter; iconSize: root.t.iconMd
        code: root.st?.repeat === "track" ? 0xF0458 : 0xF0456   // repeat-once / repeat
        ink: root.st?.repeat !== "off" ? root.t.accent : root.t.fgDim; onClicked: root.st.cycleRepeat(); tip: () => "Repeat: " + (root.st?.repeat ?? "off") }
    }

    // Tabs
    Rectangle {
      width: parent.width; height: 32; radius: root.t.radiusMd ?? 9
      color: root.t.subtle
      Row {
        anchors.fill: parent; anchors.margins: 3
        Repeater {
          model: ["Queue", "Playlists", "Search", "Devices"]
          Rectangle {
            id: tabBtn
            required property string modelData
            readonly property bool on: root.st?.tab === modelData
            width: parent.width / 4; height: parent.height; radius: root.t.radiusSm ?? 7
            color: on ? root.card : "transparent"
            Text { anchors.centerIn: parent; text: tabBtn.modelData; font.family: root.t.font; font.pixelSize: root.t.textSm
              font.weight: Font.Medium; color: tabBtn.on ? root.t.fg : root.t.fgDim }
            MouseArea {
              id: tabHit
              anchors.fill: parent; cursorShape: Qt.PointingHandCursor
              Component.onCompleted: if (root.api.feedback) root.api.feedback(tabHit)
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
      // What the panel leaves after the header and the controls; shorter lists sit at the top.
      height: Math.min(contentHeight, Math.max(0, root.height - root.restHeight(nowPlaying) - nowPlaying.restHeight(list)))
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      model: root.rows
      delegate: Rectangle {
        id: row
        required property var modelData
        width: list.width; height: 46; radius: root.t.radiusSm ?? 8
        color: modelData.current ? root.t.subtle : !root.api.feedback && rowHover.containsMouse && modelData.act ? root.ink(0.04) : "transparent"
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
            Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: row.modelData.name ?? ""
              font.family: root.t.font; font.pixelSize: root.t.textMd; font.weight: Font.Medium; color: root.t.fg }
            Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: row.modelData.sub ?? ""; visible: text !== ""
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
          Component.onCompleted: if (root.api.feedback) root.api.feedback(rowHover)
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
