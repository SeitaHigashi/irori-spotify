import QtQuick

// AI tool spotify.queue_add: adds a song or episode to the end of the queue.
QtObject {
  required property var api
  function run(args, reply) {
    const s = api.state;
    s.aiRequest("POST", "/me/player/queue?uri=" + s.enc(args.uri), null, err => reply(err ? { error: err } : { text: "Added to the queue" }));
  }
}
