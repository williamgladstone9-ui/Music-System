# Architecture & Design Notes

This explains *why* the system is built the way it is — the constraints, the
trade-offs, and how the pieces fit.

## Design constraints (and how each is met)

| Requirement | Constraint that complicates it | Solution |
|-------------|-------------------------------|----------|
| "Goes through Spotify" | Streaming needs internet; offline files are DRM-locked to the official app | **Hybrid**: `go-librespot` for live Spotify (online) + `spotdl`→`mpd` for offline files |
| "Require no internet" | Spotify can't play offline | Music is **downloaded as plain mp3** while online, then plays via MPD with zero connectivity |
| "Download music" | Need a download pipeline | `spotdl` reads Spotify metadata and grabs matching audio; managed by a background queue |
| "iPhones are remotes" | iPhone 5s stuck on iOS 12 (no SwiftUI) | Native **UIKit** app, deployment target **iOS 12** |
| "Audio out the AUX port" | Two players want the sound card | **ALSA dmix** shared mixer → headphone jack |
| "Main RT has all controls; iPhones simple" | — | Same API; the **main UI** exposes everything, the **remote** exposes only transport+volume |
| "Volume / pause / play on phones" | Volume must be consistent across sources | Volume is the **global ALSA master**, not per-player |

## Component responsibilities

### `server/` — the brain (FastAPI, async)

- **`main.py`** — HTTP REST + a `/ws` WebSocket. Serves the main UI as static
  files. Broadcasts unified state to every connected client ~1×/sec.
- **`manager.py`** — `PlayerManager`. Owns both backends and decides which is
  "active". Routes transport commands to the active one. Volume is always global.
- **`players/local_mpd.py`** — offline backend. Wraps `python-mpd2`; every call
  uses a short-lived connection in a worker thread so the event loop never
  blocks (important on a slow Tegra CPU).
- **`players/spotify_librespot.py`** — online backend. Talks to go-librespot's
  HTTP control API.
- **`audio.py`** — `amixer` wrapper for global volume / mute.
- **`downloader.py`** — async `spotdl` subprocess queue with live progress; on
  completion it triggers an MPD library rescan.
- **`connectivity.py`** — TCP-probes Spotify's API to know if we're really online
  (the hotspot interface is always "up", so we can't just check the link).

### Source-selection logic

```
preferred == "local"            -> MPD
preferred == "spotify" & online -> go-librespot   (else MPD)
preferred == "auto":
    online AND spotify is actively playing -> go-librespot
    otherwise                              -> MPD
```

This means: if you start casting Spotify, the system follows it; if the internet
drops or you stop Spotify, it transparently returns to local files.

### `main-ui/` — the RT touchscreen

Vanilla HTML/CSS/JS (no build step, runs on a low-power browser). Connects via
WebSocket with a REST polling fallback. Holds the **full** feature set: library,
downloads, source switching, settings.

### `ios-remote/` — the phones

Pure UIKit, built in code (no storyboards except the launch screen). One screen:
art, title/artist, scrubber, prev/play/next, volume+mute, connection dot.

- Uses `URLSessionWebSocketTask` on iOS 13+ for instant updates, and
  **automatically falls back to 1-second REST polling on iOS 12** (the 5s path).
- ATS is opened up for local HTTP because the RT serves plain `http://` on the
  hotspot with no certificates.

### `deploy/` — postmarketOS glue

- **OpenRC** init scripts (not systemd — pmOS is Alpine-based).
- `asound.conf` dmix so both audio sources share the jack.
- `setup-hotspot.sh` builds a `hostapd`+`dnsmasq` access point so the remotes
  have something to join with no internet.

## Network topology

```
iPhone 5s ─┐
           ├── Wi-Fi hotspot (hostapd, 172.16.42.0/24) ── Surface RT (172.16.42.1)
iPhone 5s ─┘                                                  ├ :8000  FastAPI (UI + API + WS)
                                                             ├ :6600  MPD (localhost only)
                                                             └ :3678  go-librespot API (localhost only)
```

Only port **8000** is exposed to the remotes; MPD and go-librespot stay bound to
`127.0.0.1`.

## Why these specific tools

- **go-librespot** over classic `librespot`: it ships a first-class HTTP +
  WebSocket control API, so the manager can drive it and read now-playing state
  cleanly.
- **MPD** for offline: rock-solid, tiny footprint, great for a low-power device,
  and it natively does playlists, library scans, repeat/shuffle.
- **spotdl** for downloads: takes Spotify links directly, preserving the
  "everything is a Spotify link" UX while producing portable files.
- **ALSA dmix** for mixing + a single **hardware mixer** for volume: guarantees
  the iPhone volume == the actual AUX output, regardless of source.

## Extending it

- **More remotes**: any device on the hotspot can open `http://172.16.42.1:8000`
  in a browser and get the full controller — the system is already multi-client.
- **Playlists on the remote**: the API already exposes `/api/playlists` and
  `/api/library/*`; add a list screen to the iOS app if desired.
- **Album art for local files**: serve embedded art from MPD via a small
  `/api/art?uri=` endpoint and point `artwork_url` at it.
- **Physical buttons / rotary encoder** on the RT GPIO could call the same API.
