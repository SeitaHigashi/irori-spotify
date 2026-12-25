import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "lib/pkce.js" as Pkce

// Shared by the element, panel and tile. Holds the login, talks to the Web API and follows the
// local Spotify player over MPRIS.
// Power: nothing here runs on its own. The API is called when the panel opens, when its tab
// changes and when something is pressed. The one timer that polls (/me/player every 5 s) runs only
// while the panel is open and playback is on another device (no MPRIS player to follow).
QtObject {
  id: s
  required property var api

  readonly property string clientId: (api.settings.clientId ?? "").trim()
  readonly property int port: 8973
  readonly property string redirectUri: "http://127.0.0.1:" + port + "/callback"
  readonly property string scopes: "user-read-playback-state user-modify-playback-state user-read-currently-playing "
    + "user-library-read user-library-modify playlist-read-private playlist-read-collaborative"
  readonly property string tokenFile: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
    + "/irori/spotify-token"
  readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/irori/spotify"

  // ---- Login ---------------------------------------------------------------------------------
  property string refreshToken: ""
  property string accessToken: ""
  property double expiresAt: 0
  property bool tokenLoaded: false
  readonly property bool loggedIn: refreshToken !== ""
  property string userName: ""
  property string userId: ""
  // "" | "waiting" (browser opened, waiting for the redirect) | "exchanging"
  property string loginStage: ""
  property string authUrl: ""
  property bool listenerMissing: false   // no python3: the user pastes the redirect address
  property string verifier: ""
  property string oauthState: ""

  // ---- Status shown in the panel ----------------------------------------------------------------
  property string error: ""
  property bool premiumMissing: false
  property bool offline: false
  property double retryUntil: 0

  // ---- Local player (MPRIS) ---------------------------------------------------------------------
  readonly property MprisPlayer player: Mpris.players.values.find(p =>
    /spotify/i.test((p.identity ?? "") + " " + (p.dbusName ?? ""))) ?? null
  readonly property string mprisUri: {
    const id = String(player?.metadata?.["mpris:trackid"] ?? "").match(/track[:\/]([A-Za-z0-9]{22})/);
    return id ? "spotify:track:" + id[1] : "";
  }

  // ---- Web API state ------------------------------------------------------------------------------
  property var playback: null      // GET /me/player (null: nothing playing anywhere)
  property double playbackAt: 0     // when playback was read, for its progress
  property var devices: []
  property var queue: []
  property var playlists: []
  property var results: []
  property string query: ""
  property bool liked: false
  property string likedUri: ""
  property string tab: "Queue"      // Queue / Playlists / Search / Devices
  property bool panelOpen: false

  // What the panel shows: the local player when there is one, else the API's playback.
  readonly property bool local: player !== null
  readonly property string trackUri: local ? mprisUri : (playback?.item?.uri ?? "")
  readonly property string title: local ? (player.trackTitle ?? "") : (playback?.item?.name ?? "")
  readonly property string artist: local ? (player.trackArtist ?? "")
    : (playback?.item?.artists ?? (playback?.item?.show ? [playback.item.show] : [])).map(a => a.name).join(", ")
  readonly property string artUrl: local ? (player.trackArtUrl ?? "")
    : ((playback?.item?.album?.images ?? playback?.item?.images ?? [])[0]?.url ?? "")
  readonly property bool playing: local ? player.isPlaying : (playback?.is_playing ?? false)
  readonly property real length: local ? (player.length ?? 0) : (playback?.item?.duration_ms ?? 0) / 1000
  readonly property string deviceName: playback?.device?.name ?? (local ? (player.identity ?? "This computer") : "")
  readonly property bool shuffle: playback?.shuffle_state ?? (local && player.shuffleSupported ? player.shuffle : false)
  readonly property string repeat: playback?.repeat_state ?? "off"   // off / context / track

  // Seconds into the track. The panel calls tick() once a second while it is open and playing.
  property real position: 0
  function tick() {
    if (local) { player.positionChanged(); position = player.position; }
    else position = Math.min(length, ((playback?.progress_ms ?? 0) + (playing ? Date.now() - playbackAt : 0)) / 1000);
  }
  onTrackUriChanged: { tick(); if (panelOpen) checkLiked(); }

  // ---- Panel lifecycle ------------------------------------------------------------------------------
  function setPanelOpen(open) {
    panelOpen = open;
    if (!open || !loggedIn) return;
    if (!userName) fetchMe();
    refreshPlayer();
    checkLiked();
    refreshTab();
  }
  function setTab(t) { tab = t; refreshTab(); }
  function refreshTab() {
    if (!loggedIn || !panelOpen) return;
    if (tab === "Queue") refreshQueue();
    else if (tab === "Playlists") refreshPlaylists();
    else if (tab === "Devices") refreshDevices();
  }

  property Timer poll: Timer {
    running: s.panelOpen && s.loggedIn && !s.local && !s.offline
    interval: 5000
    repeat: true
    onTriggered: s.refreshPlayer()
  }
  // Re-read the player shortly after a command, once Spotify has applied it.
  property Timer settle: Timer {
    interval: 700
    onTriggered: { s.refreshPlayer(); if (s.tab === "Queue" || s.tab === "Devices") s.refreshTab(); }
  }
  property Timer searchDelay: Timer { interval: 400; onTriggered: s.runSearch() }

  // ---- HTTP -------------------------------------------------------------------------------------------
  function enc(v) { return encodeURIComponent(v); }

  property var waiting: []   // callbacks waiting for a fresh access token
  function withToken(cb, fail) {
    if (accessToken && Date.now() < expiresAt - 60000) { cb(accessToken); return; }
    waiting.push({ cb: cb, fail: fail });
    if (waiting.length > 1) return;
    tokenPost("grant_type=refresh_token&refresh_token=" + enc(refreshToken) + "&client_id=" + enc(clientId), ok => {
      const w = waiting;
      waiting = [];
      for (const f of w) ok ? f.cb(accessToken) : f.fail?.();
    });
  }

  function tokenPost(form, done) {
    const x = new XMLHttpRequest();
    x.open("POST", "https://accounts.spotify.com/api/token");
    x.setRequestHeader("Content-Type", "application/x-www-form-urlencoded");
    x.onreadystatechange = () => {
      if (x.readyState !== XMLHttpRequest.DONE) return;
      let j = null;
      try { j = JSON.parse(x.responseText); } catch (e) {}
      s.offline = x.status === 0;
      if (x.status === 200 && j?.access_token) {
        s.accessToken = j.access_token;
        s.expiresAt = Date.now() + 1000 * (j.expires_in || 3600);
        if (j.refresh_token && j.refresh_token !== s.refreshToken) s.saveToken(j.refresh_token);
        done(true);
        return;
      }
      if (j?.error === "invalid_grant" && s.loginStage === "") { s.logout(); s.error = "The login has expired. Log in again."; }
      else if (x.status !== 0) s.error = "Spotify login failed: " + (j?.error_description || j?.error || x.status);
      done(false);
    };
    x.send(form);
  }

  // method, path under /v1 (or a full URL), JSON body or null, cb(status, json).
  function request(method, path, body, cb, retried) {
    if (!loggedIn || !clientId) return;
    if (Date.now() < retryUntil) { cb?.(429, null); return; }
    withToken(tok => {
      const x = new XMLHttpRequest();
      x.open(method, path.startsWith("https://") ? path : "https://api.spotify.com/v1" + path);
      x.setRequestHeader("Authorization", "Bearer " + tok);
      if (body) x.setRequestHeader("Content-Type", "application/json");
      x.onreadystatechange = () => {
        if (x.readyState !== XMLHttpRequest.DONE) return;
        s.offline = x.status === 0;
        if (x.status === 401 && !retried) { s.accessToken = ""; s.request(method, path, body, cb, true); return; }
        let j = null;
        try { j = x.responseText ? JSON.parse(x.responseText) : null; } catch (e) {}
        if (x.status === 429) s.retryUntil = Date.now() + 1000 * (parseInt(x.getResponseHeader("Retry-After")) || 5);
        const reason = j?.error?.reason ?? "";
        if (x.status === 403 && (reason === "PREMIUM_REQUIRED" || /premium/i.test(j?.error?.message ?? ""))) s.premiumMissing = true;
        else if (x.status >= 200 && x.status < 300 && method !== "GET") s.premiumMissing = false;
        if (x.status === 404 && reason === "NO_ACTIVE_DEVICE") { s.error = "Pick a device to play on."; s.setTab("Devices"); }
        cb?.(x.status, j);
      };
      x.send(body ? JSON.stringify(body) : (method === "GET" || method === "DELETE" ? null : ""));
    }, () => cb?.(0, null));
  }
  // A player command: clear the last error, then re-read the player once it has applied.
  function command(method, path, body) {
    error = "";
    request(method, path, body, st => { if (st >= 200 && st < 300) settle.restart(); });
  }

  // ---- For AI tools (plugin.json "tools"; tools/*.qml) -------------------------------------------------
  // "" when the Web API can be used, else a sentence for the model.
  function aiError() {
    if (!clientId) return "Spotify has no Client ID yet: set one up in Settings > Plugins > Spotify";
    if (!loggedIn) return "Spotify is not logged in: log in from the Spotify panel";
    return "";
  }
  // One API call for a tool: done(error or null, json). Errors are sentences the model can act on.
  function aiRequest(method, path, body, done) {
    const e = aiError();
    if (e) { done(e, null); return; }
    request(method, path, body, (st, j) => {
      if (st >= 200 && st < 300) { if (method !== "GET" && panelOpen) settle.restart(); done(null, j); }
      else if (st === 0) done("Spotify is unreachable (no network)", null);
      else if (st === 429) done("Spotify is rate limiting: try again in a few seconds", null);
      else if (st === 403 && premiumMissing) done("this needs Spotify Premium", null);
      else if (st === 404 && j?.error?.reason === "NO_ACTIVE_DEVICE") done("no Spotify device is active: open Spotify on a device, or use spotify.transfer", null);
      else done("Spotify answered " + st + (j?.error?.message ? ": " + j.error.message : ""), null);
    });
  }
  // What the player is doing, from a /me/player answer (null: nothing playing anywhere).
  function aiPlayback(j) {
    const it = j?.item;
    if (!j || !it) return { playing: false, note: "nothing is playing on any Spotify device" };
    const artists = (it.artists ?? (it.show ? [it.show] : [])).map(a => a.name).join(", ");
    return { playing: j.is_playing === true, title: it.name, artist: artists, album: it.album?.name ?? it.show?.name ?? "", uri: it.uri,
             device: j.device?.name ?? "", position_s: Math.round((j.progress_ms ?? 0) / 1000), length_s: Math.round((it.duration_ms ?? 0) / 1000),
             shuffle: j.shuffle_state === true, repeat: j.repeat_state ?? "off" };
  }

  // ---- Reads --------------------------------------------------------------------------------------------
  function fetchMe() {
    request("GET", "/me", null, (st, j) => { if (st === 200) { s.userName = j.display_name || j.id; s.userId = j.id; } });
  }
  function refreshPlayer() {
    request("GET", "/me/player?additional_types=episode", null, (st, j) => {
      if (st === 200) { s.playback = j; s.playbackAt = Date.now(); s.tick(); }
      else if (st === 204) s.playback = null;
    });
  }
  function refreshDevices() {
    request("GET", "/me/player/devices", null, (st, j) => { if (st === 200) s.devices = j.devices ?? []; });
  }
  function refreshQueue() {
    request("GET", "/me/player/queue", null, (st, j) => { if (st === 200) s.queue = (j.queue ?? []).slice(0, 20); });
  }
  function refreshPlaylists() {
    request("GET", "/me/playlists?limit=50", null, (st, j) => {
      if (st !== 200) return;
      s.playlists = (j.items ?? []).filter(p => p).map(p => ({
        name: p.name, uri: p.uri, image: (p.images ?? [])[0]?.url ?? "",
        sub: (p.owner?.display_name ?? "") + ((p.items ?? p.tracks)?.total !== undefined ? " · " + (p.items ?? p.tracks).total + " songs" : "")
      }));
      cache.setText(JSON.stringify(s.playlists));
    });
  }
  function checkLiked() {
    const uri = trackUri;
    if (!uri.startsWith("spotify:track:")) { liked = false; likedUri = ""; return; }
    request("GET", "/me/library/contains?uris=" + enc(uri), null, (st, j) => {
      if (st === 200 && uri === s.trackUri) { s.liked = !!j?.[0]; s.likedUri = uri; }
    });
  }
  function search(q) { query = q; searchDelay.restart(); }
  function runSearch() {
    const q = query.trim();
    if (!q) { results = []; return; }
    find(q, (st, items) => { if (st === 200 && q === s.query.trim()) s.results = items; });
  }
  // cb(status, items): songs, albums and playlists for some words.
  function find(q, cb) {
    request("GET", "/search?type=track,album,playlist&limit=5&q=" + enc(q), null, (st, j) => {
      if (st !== 200) { cb(st, []); return; }
      const img = a => (a ?? [])[0]?.url ?? "";
      cb(st, [].concat(
        (j.tracks?.items ?? []).filter(t => t).map(t => ({ name: t.name, sub: "Song · " + t.artists.map(a => a.name).join(", "), uri: t.uri, image: img(t.album?.images), track: true })),
        (j.albums?.items ?? []).filter(a => a).map(a => ({ name: a.name, sub: "Album · " + a.artists.map(x => x.name).join(", "), uri: a.uri, image: img(a.images) })),
        (j.playlists?.items ?? []).filter(p => p).map(p => ({ name: p.name, sub: "Playlist · " + (p.owner?.display_name ?? ""), uri: p.uri, image: img(p.images) }))));
    });
  }

  // ---- Launcher (plugin.json "launcher") -----------------------------------------------------------------
  // Typed as usual: the playlists from the last time (nothing is sent). "sp words": a search. Enter plays.
  readonly property var launcherItems: playlists.map(p => ({ id: p.uri, name: p.name, uri: p.uri, icon: 0xF0CB8,
    desc: "Playlist" + (p.sub ? " · " + p.sub : "") }))
  function launcherSearch(text, done) {
    if (!clientId || !loggedIn) { done({ error: "Spotify is not logged in", settings: true }); return; }
    find(text, (st, items) => {
      if (st !== 200) {
        done({ error: st === 0 ? "Spotify is unreachable" : st === 429 ? "Spotify is rate limiting: try again in a few seconds" : "Spotify answered " + st });
        return;
      }
      // Eight rows at most: 4 songs, 2 albums, 2 playlists.
      const pick = (kind, head, n) => items.filter(i => i.uri.startsWith("spotify:" + kind + ":")).slice(0, n)
        .map(i => ({ id: i.uri, name: i.name, uri: i.uri, track: i.track === true, image: i.image, desc: i.sub.replace(/^\w+ · /, ""), head: head }));
      done({ items: [].concat(pick("track", "Songs", 4), pick("album", "Albums", 2), pick("playlist", "Playlists", 2)) });
    });
  }
  function launcherRun(item, done) {
    aiRequest("PUT", "/me/player/play", item.track ? { uris: [item.uri] } : { context_uri: item.uri }, e => done(e ?? ""));
  }

  // ---- Commands -----------------------------------------------------------------------------------------
  function togglePlay() {
    if (local && player.canTogglePlaying) { player.togglePlaying(); return; }
    const v = !playing;
    command("PUT", v ? "/me/player/play" : "/me/player/pause", null);
    if (playback) {
      playback = Object.assign({}, playback, { is_playing: v, progress_ms: position * 1000 });
      playbackAt = Date.now();
    }
  }
  function next() { if (local && player.canGoNext) player.next(); else command("POST", "/me/player/next", null); }
  function previous() { if (local && player.canGoPrevious) player.previous(); else command("POST", "/me/player/previous", null); }
  function seek(sec) {
    if (local && player.canSeek) { player.position = sec; position = sec; return; }
    command("PUT", "/me/player/seek?position_ms=" + Math.round(sec * 1000), null);
  }
  function toggleShuffle() {
    const v = !shuffle;
    command("PUT", "/me/player/shuffle?state=" + v, null);
    if (playback) playback = Object.assign({}, playback, { shuffle_state: v });
  }
  function cycleRepeat() {
    const v = repeat === "off" ? "context" : repeat === "context" ? "track" : "off";
    command("PUT", "/me/player/repeat?state=" + v, null);
    if (playback) playback = Object.assign({}, playback, { repeat_state: v });
  }
  function toggleLike() {
    const uri = trackUri;
    if (!uri.startsWith("spotify:track:")) return;
    const v = !liked;
    liked = v;
    likedUri = uri;
    request(v ? "PUT" : "DELETE", "/me/library?uris=" + enc(uri), null, st => { if (st >= 300 && uri === s.trackUri) s.liked = !v; });
  }
  // A track plays alone; an album, playlist or Liked Songs plays as a context.
  function play(item) {
    if (item.track) command("PUT", "/me/player/play", { uris: [item.uri] });
    else command("PUT", "/me/player/play", { context_uri: item.uri });
  }
  function transfer(id) {
    command("PUT", "/me/player", { device_ids: [id], play: true });
    devices = devices.map(d => Object.assign({}, d, { is_active: d.id === id }));
  }
  function likedSongsUri() { return userId ? "spotify:user:" + userId + ":collection" : ""; }

  // ---- Login flow -----------------------------------------------------------------------------------------
  function login() {
    error = "";
    if (!clientId) { error = "Enter your Client ID first."; return; }
    listenerMissing = false;
    loginStage = "waiting";
    random.running = true;
  }
  function cancelLogin() { loginStage = ""; listener.running = false; }
  // The address Spotify sent the browser to (from the listener, or pasted by the user).
  function finishLogin(address) {
    const q = {};
    const qs = String(address).trim().split("?")[1] ?? "";
    for (const kv of qs.split("#")[0].split("&")) {
      const i = kv.indexOf("=");
      if (i > 0) q[kv.slice(0, i)] = decodeURIComponent(kv.slice(i + 1).replace(/\+/g, " "));
    }
    listener.running = false;
    if (q.error) { loginStage = ""; error = q.error === "access_denied" ? "Login was cancelled." : "Spotify refused the login: " + q.error; return; }
    if (!q.code) { error = "That address has no login code in it."; return; }
    if (q.state !== oauthState) { loginStage = ""; error = "That address is from another login. Try again."; return; }
    loginStage = "exchanging";
    tokenPost("grant_type=authorization_code&code=" + enc(q.code) + "&redirect_uri=" + enc(redirectUri)
      + "&client_id=" + enc(clientId) + "&code_verifier=" + enc(verifier), ok => {
        s.loginStage = "";
        s.verifier = "";
        if (!ok) return;
        s.error = "";
        s.fetchMe();
        if (s.panelOpen) s.setPanelOpen(true);
      });
  }
  function logout() {
    refreshToken = ""; accessToken = ""; expiresAt = 0;
    userName = ""; userId = ""; playback = null; devices = []; queue = []; results = [];
    clearToken.running = true;
  }

  // Two random strings from /dev/urandom: the PKCE verifier (86 chars) and the OAuth state.
  property Process random: Process {
    command: ["sh", "-c", "for n in 64 18; do head -c $n /dev/urandom | base64 -w0 | tr '+/' '-_' | tr -d '='; echo; done"]
    stdout: StdioCollector {
      onStreamFinished: {
        const [v, st] = text.trim().split("\n");
        s.verifier = v;
        s.oauthState = st;
        s.authUrl = "https://accounts.spotify.com/authorize?response_type=code&client_id=" + s.enc(s.clientId)
          + "&scope=" + s.enc(s.scopes) + "&redirect_uri=" + s.enc(s.redirectUri) + "&state=" + s.enc(st)
          + "&code_challenge_method=S256&code_challenge=" + Pkce.challenge(v);
        s.listener.running = true;
        Qt.openUrlExternally(s.authUrl);
      }
    }
  }
  // One-shot HTTP listener on 127.0.0.1 for the redirect (python3). It prints the request path
  // and exits; it gives up after 5 minutes. Without python3 the panel asks for the address instead.
  readonly property string listenerPy: `
import http.server, sys
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        ok = self.path.startswith("/callback")
        self.send_response(200 if ok else 404)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.end_headers()
        if ok:
            self.wfile.write(b"<p style='font:16px sans-serif;margin:40px'>irori-spotify: done. You can close this tab.</p>")
            print(self.path, flush=True)
            self.server.done = True
    def log_message(self, *a): pass
s = http.server.HTTPServer(("127.0.0.1", int(sys.argv[1])), H)
s.done = False
while not s.done: s.handle_request()
`
  property Process listener: Process {
    command: ["sh", "-c", "command -v python3 >/dev/null || exit 127; exec timeout 300 python3 -c \"$1\" \"$2\"",
      "sh", s.listenerPy, String(s.port)]
    stdout: SplitParser { onRead: line => { if (line.startsWith("/callback")) s.finishLogin(line); } }
    onExited: code => {
      if (code === 127 || (code === 1 && s.loginStage === "waiting")) s.listenerMissing = true;
      else if (code === 124 && s.loginStage === "waiting") { s.loginStage = ""; s.error = "Login timed out. Try again."; }
    }
  }

  // ---- Token storage: the keyring (secret-tool) when it works, else a 0600 file -------------------
  readonly property string tokenSh: `
f="$1"
case "$2" in
get) timeout 5 secret-tool lookup service irori-spotify 2>/dev/null || cat "$f" 2>/dev/null ;;
set) if printf %s "$TOKEN" | timeout 5 secret-tool store --label=irori-spotify service irori-spotify 2>/dev/null; then rm -f "$f"
     else mkdir -p "$(dirname "$f")" && (umask 077; printf %s "$TOKEN" > "$f"); fi ;;
clear) timeout 5 secret-tool clear service irori-spotify 2>/dev/null; rm -f "$f" ;;
esac`
  property Process loadToken: Process {
    running: true
    command: ["sh", "-c", s.tokenSh, "sh", s.tokenFile, "get"]
    stdout: StdioCollector { onStreamFinished: { s.refreshToken = text.trim(); s.tokenLoaded = true; } }
  }
  property Process storeToken: Process { command: ["sh", "-c", s.tokenSh, "sh", s.tokenFile, "set"] }
  property Process clearToken: Process { command: ["sh", "-c", s.tokenSh, "sh", s.tokenFile, "clear"] }
  function saveToken(t) {
    refreshToken = t;
    storeToken.environment = { TOKEN: t };
    storeToken.running = true;
  }

  // Playlists from the last time, shown until the panel's read comes back.
  property FileView cache: FileView {
    path: s.cacheDir + "/playlists.json"
    printErrors: false
    atomicWrites: true
    onLoaded: { try { if (!s.playlists.length) s.playlists = JSON.parse(text()); } catch (e) {} }
  }
  property Process mkCache: Process { running: true; command: ["mkdir", "-p", s.cacheDir] }
}
