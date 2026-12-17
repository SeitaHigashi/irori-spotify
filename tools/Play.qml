import QtQuick

// AI tool spotify.play: plays a uri (track, album, playlist, artist) or the best match for some words.
QtObject {
  required property var api
  function start(s, uri, label, reply) {
    const body = uri.startsWith("spotify:track:") || uri.startsWith("spotify:episode:") ? { uris: [uri] } : { context_uri: uri };
    s.aiRequest("PUT", "/me/player/play", body, err => reply(err ? { error: err } : { text: "Playing " + label }));
  }
  function run(args, reply) {
    const s = api.state;
    if (args.uri) { start(s, args.uri, args.uri, reply); return; }
    if (!args.query) { reply({ error: "give a uri (from spotify.search) or a query" }); return; }
    s.aiRequest("GET", "/search?type=track&limit=1&q=" + s.enc(args.query), null, (err, j) => {
      const t = j?.tracks?.items?.[0];
      if (err || !t) { reply({ error: err || "no song matches \\"" + args.query + "\\"" }); return; }
      start(s, t.uri, t.name + " by " + t.artists.map(a => a.name).join(", "), reply);
    });
  }
}
