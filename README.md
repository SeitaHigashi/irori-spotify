# irori-spotify

A plugin for [irori](https://github.com/SeitaHigashi/irori) that controls Spotify through the
[Spotify Web API](https://developer.spotify.com/documentation/web-api).

- **Right island:** the Spotify mark. A click opens the panel.
- **Panel:** the current track with play/pause, previous/next, seek, shuffle, repeat and ♥ (save to
  Liked Songs), then tabs for **Queue**, **Playlists**, **Search** and **Devices** (Spotify Connect:
  move playback to another device).
- **Control Center tile:** *Spotify Connect*, showing the current device. A click opens the panel on Devices.
- **Launcher:** your playlists appear as you type, and `sp words` searches songs, albums and playlists; Enter
  plays. Needs an irori with launcher plugins.

Playback control needs **Spotify Premium**.
Needs irori 0.41 or later (panel sizes on the widget grid).

## Install

```sh
git clone https://github.com/SeitaHigashi/irori-spotify ~/.config/irori/plugins/spotify
```

The folder must be named `spotify` (the plugin id). Then in irori: **Settings › Plugins › Rescan**,
and switch **Spotify** on.

### With Nix

The flake exports the plugin as `packages.<system>.default`, for irori's home-manager module:

```nix
{
  inputs.irori.url = "github:SeitaHigashi/irori";
  # This is a SHA-256 git repository, which Nix's github: and git+ fetchers can't lock yet:
  # pin a commit tarball (replace <commit> with a commit of main).
  inputs.irori-spotify = {
    url = "https://github.com/SeitaHigashi/irori-spotify/archive/<commit>.tar.gz";
    inputs.irori.follows = "irori";
  };
  # in your home-manager configuration:
  imports = [ inputs.irori.homeManagerModules.default ];
  programs.irori.plugins = [ inputs.irori-spotify.packages.${pkgs.system}.default ];
}
```

It still starts off: switch it on in Settings › Plugins. The Client ID is entered in irori Settings, not in Nix.

Optional: `python3` (catches the login redirect on its own; without it you paste the address) and
`secret-tool` from libsecret (keeps the login in the keyring; without it, in a 0600 file), and
Qt's image formats plugin (`qt6.qtimageformats` on NixOS) for WebP playlist covers.

## Set up your Spotify app

Each person uses their own Spotify app: a Development Mode app allows at most 5 users.

1. Open the [Spotify Developer Dashboard](https://developer.spotify.com/dashboard) and create an app.
2. Add the redirect URI `http://127.0.0.1:8973/callback` (Spotify no longer accepts `localhost`).
3. Tick **Web API**, save, and copy the app's **Client ID**.
4. In irori, open Settings › Plugins › Spotify (or the panel's gear; irori 0.20 or later), paste the Client ID and press **Log in**.
   Agree in the browser; the panel logs in when the browser comes back.

The login uses OAuth 2.0 with PKCE, so there is no client secret. Only the refresh token is stored:
in the keyring (`secret-tool`, service `irori-spotify`) or `~/.local/state/irori/spotify-token`.
Log out from its page in irori Settings (the panel's gear, or Settings › Plugins) to remove it.

## AI tools

With irori's AI tool registry (irori 0.7+), the plugin offers these to an AI (irori-agent, or any MCP client when irori's
MCP server is on). Reading is automatic, the rest asks first (Settings › AI tools). Names are `spotify.*`; for another media
player on the computer use `irori.now_playing`.

| Tool | Does | Reads / changes |
|---|---|---|
| `spotify.now_playing` | What Spotify plays, here or on another device (Connect) | reads |
| `spotify.search` | Songs, albums and playlists for some words | reads |
| `spotify.play` | A uri, or the best song for some words (Premium) | changes |
| `spotify.queue_add` | A song at the end of the queue | changes |
| `spotify.transfer` | Move playback to another device, by name | changes |
| `spotify.like` | Add / remove the current song in Liked Songs | changes |

The tools use the same login as the panel and call the Web API only when asked.

## Power use

The island and the tile follow the local Spotify player over MPRIS, so they make no API calls.
The API is called when the panel opens, when you switch tabs and when you press something. Only while
the panel is open and Spotify plays on another device (no local player to follow), the player is read
every 5 seconds. Nothing runs while the panel is closed.

## Develop

```sh
nix develop path:.   # path:. works around Nix's libgit2 not opening a SHA-256 repository
qsdev up             # VM with this checkout at ~/.config/irori/plugins/spotify
qsdev enable spotify # first boot / fresh guest disk
qsdev reload         # after editing QML (9p does not forward inotify)
plugin-lint          # irori's plugin components check + qmllint syntax check
```

`dev-vm.nix` adds `python3` to the guest so the plugin can catch the OAuth redirect on 127.0.0.1 by itself.

## License

MIT
