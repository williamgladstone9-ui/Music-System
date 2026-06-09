# 🎵 Modular Music System

A self-contained, **internet-optional** music system built around a **Surface RT
running postmarketOS** as the brain, with **two iPhone 5s acting as wireless
remotes**. Audio plays out the RT's **headphone / AUX jack**.

```
                       ┌─────────────────────────────────────────┐
                       │           SURFACE RT (postmarketOS)       │
                       │                                           │
   iPhone 5s  ───┐     │   ┌───────────────┐   ┌──────────────┐   │
   (remote)      │     │   │  FastAPI server│   │   Main UI    │   │
                 ├─Wi-Fi───┤  REST + WS      │◄──┤ (touchscreen)│   │
   iPhone 5s  ───┘ hotspot │  PlayerManager  │   └──────────────┘   │
   (remote)            │   └───────┬─────────┘                      │
                       │           │  routes to active source       │
                       │   ┌───────┴───────┐                        │
                       │   │               │                        │
                       │ ONLINE          OFFLINE                    │
                       │ go-librespot     MPD (local mp3s)          │
                       │ (real Spotify)   (downloaded via spotdl)   │
                       │   │               │                        │
                       │   └──────┬────────┘                        │
                       │     ALSA dmix (shared mixer)               │
                       │          │                                 │
                       │     ►  AUX / headphone jack  ◄ global vol  │
                       └─────────────────────────────────────────┘
```

## What it does

- **Main RT** holds **all the music** and **all the download/library controls**
  plus full playback — served as a rich touchscreen web UI.
- **iPhones are pure remotes**: play / pause, skip, and volume. Nothing else.
- **No internet required to play or control** anything. Internet is only needed
  to *download* new music (or to stream live Spotify when you happen to be
  online).
- **One global volume** at the ALSA hardware layer = the real AUX-jack volume,
  identical no matter which source is playing.

## The "Spotify + no internet" reality (important)

Spotify streaming legally requires internet, and Spotify's own offline files are
encrypted to the official app (which can't run on postmarketOS/ARM). So this
system uses a **hybrid** model:

| Mode | Backend | Needs internet? | What it is |
|------|---------|-----------------|------------|
| **Offline** | **MPD** | ❌ No | Plays real `.mp3` files downloaded from your Spotify playlists via **spotdl**. This is the "no internet" path. |
| **Online** | **go-librespot** | ✅ Yes | Turns the RT into a real **Spotify Connect** speaker (needs Premium). |

The `PlayerManager` auto-selects: Spotify when online & playing, otherwise local
files. You can also force a source from the main UI.

## Repository layout

```
modular-music-system/
├── server/              # The brain — FastAPI control server (runs on the RT)
│   ├── app/
│   │   ├── main.py          # REST + WebSocket API, serves the main UI
│   │   ├── manager.py       # unifies both backends, source selection
│   │   ├── audio.py         # global ALSA volume / mute
│   │   ├── downloader.py    # spotdl download queue
│   │   ├── connectivity.py  # online/offline detection
│   │   ├── config.py        # all host-specific settings
│   │   └── players/         # MPD (offline) + go-librespot (online) backends
│   └── requirements.txt
├── main-ui/             # The RT touchscreen UI (library, downloads, playback)
│   ├── index.html
│   └── assets/{style.css, app.js}
├── ios-remote/          # Native iOS remote (UIKit, iOS 12 → runs on iPhone 5s)
│   ├── MusicRemote/{AppDelegate,RemoteViewController,MusicClient}.swift
│   └── project.yml          # XcodeGen project spec
├── deploy/              # postmarketOS install: OpenRC services, ALSA, hotspot
│   ├── install.sh
│   ├── setup-hotspot.sh
│   ├── openrc/{mms-server, go-librespot}
│   └── configs/{mpd.conf, go-librespot.yml, asound.conf}
└── docs/                # SETUP.md, ARCHITECTURE.md, screenshots
```

## Quick start

On the Surface RT (postmarketOS):

```sh
git clone <this repo> && cd modular-music-system
sudo sh deploy/install.sh          # packages, venv, MPD, ALSA, services
sudo sh deploy/setup-hotspot.sh    # turn the RT into a Wi-Fi access point
```

Then open `http://<RT-IP>:8000` on the RT's screen, and build the iOS remote
onto each iPhone 5s (see **docs/SETUP.md**).

Full details: **[docs/SETUP.md](docs/SETUP.md)** ·
Design notes: **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)**
