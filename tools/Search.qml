import QtQuick

// AI tool spotify.search: songs, albums and playlists matching some words; the uri of a result goes to spotify.play.
QtObject {
  required property var api
  function run(args, reply) {
    const s = api.state;
    const kinds = args.type ? [args.type] : ["track", "album", "playlist"];
    const limit = args.limit ?? 5;
    s.aiRequest("GET", "/search?type=" + kinds.join(",") + "&limit=" + limit + "&q=" + s.enc(args.query), null, (err, j) => {
      if (err) { reply({ error: err }); return; }
      const out = [];
      for (const t of (j.tracks?.items ?? [])) if (t) out.push({ kind: "track", name: t.name, by: t.artists.map(a => a.name).join(", "), album: t.album?.name ?? "", uri: t.uri });
      for (const a of (j.albums?.items ?? [])) if (a) out.push({ kind: "album", name: a.name, by: a.artists.map(x => x.name).join(", "), uri: a.uri });
      for (const p of (j.playlists?.items ?? [])) if (p) out.push({ kind: "playlist", name: p.name, by: p.owner?.display_name ?? "", uri: p.uri });
      reply({ data: { results: out } });
    });
  }
}
