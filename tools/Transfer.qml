import QtQuick

// AI tool spotify.transfer: moves playback to another Spotify device (by name or id).
QtObject {
  required property var api
  function run(args, reply) {
    const s = api.state;
    s.aiRequest("GET", "/me/player/devices", null, (err, j) => {
      if (err) { reply({ error: err }); return; }
      const list = j.devices ?? [], want = String(args.device).toLowerCase();
      const d = list.find(x => x.id === args.device) ?? list.find(x => x.name.toLowerCase() === want) ?? list.find(x => x.name.toLowerCase().includes(want));
      if (!d) { reply({ error: "no device called \\"" + args.device + "\\". Devices: " + (list.map(x => x.name).join(", ") || "none") }); return; }
      s.aiRequest("PUT", "/me/player", { device_ids: [d.id], play: args.play !== false }, e => reply(e ? { error: e } : { text: "Playback moved to " + d.name }));
    });
  }
}
