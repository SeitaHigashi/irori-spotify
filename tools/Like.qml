import QtQuick

// AI tool spotify.like: adds the current song to Liked Songs, or removes it.
QtObject {
  required property var api
  function run(args, reply) {
    const s = api.state;
    const apply = uri => {
      if (!uri.startsWith("spotify:track:")) { reply({ error: "the current item is not a song" }); return; }
      s.aiRequest(args.liked ? "PUT" : "DELETE", "/me/library?uris=" + s.enc(uri), null, err => {
        if (!err && uri === s.trackUri) { s.liked = args.liked; s.likedUri = uri; }
        reply(err ? { error: err } : { text: args.liked ? "Added to Liked Songs" : "Removed from Liked Songs" });
      });
    };
    if (s.local && s.trackUri) { apply(s.trackUri); return; }
    s.aiRequest("GET", "/me/player", null, (err, j) => err ? reply({ error: err }) : j?.item?.uri ? apply(j.item.uri) : reply({ error: "nothing is playing" }));
  }
}
