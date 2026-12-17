import QtQuick

// AI tool spotify.now_playing: what Spotify plays, on this computer or on any other device (Spotify Connect).
QtObject {
  required property var api
  function run(args, reply) {
    const s = api.state;
    if (s.local) {   // the Spotify app on this computer, read over MPRIS (no network)
      s.tick();
      reply({ data: { playing: s.playing, title: s.title, artist: s.artist, album: s.player.trackAlbum ?? "", uri: s.trackUri,
                      device: s.deviceName, position_s: Math.round(s.position), length_s: Math.round(s.length) } });
      return;
    }
    s.aiRequest("GET", "/me/player?additional_types=episode", null, (err, j) => reply(err ? { error: err } : { data: s.aiPlayback(j) }));
  }
}
