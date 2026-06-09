# Setup Guide

Step-by-step build of the Modular Music System: the Surface RT brain, the Wi-Fi
hotspot, the audio output, and the two iPhone 5s remotes.

---

## 0. Hardware & OS checklist

- **Surface RT** with **postmarketOS** installed (Alpine-based, **OpenRC**).
- A **USB or onboard Wi-Fi** adapter that supports **AP (access point) mode**
  (`iw list` → look for `AP` under "Supported interface modes"). The Surface
  RT's built-in Marvell chip can be finicky; a cheap known-AP-capable USB dongle
  is the safest bet.
- A **3.5 mm AUX cable** from the RT's headphone jack to your speakers/amp.
- **2× iPhone 5s** (these max out at **iOS 12.5.7**).
- A **Mac** (or a CI Mac) to build/sign the iOS remote app — iOS apps can only
  be compiled with Xcode.

---

## 1. Install the system on the RT

From a root shell on the RT:

```sh
git clone <this repo> /home/music/modular-music-system
cd /home/music/modular-music-system
sh deploy/install.sh
```

`install.sh` will:

1. install `mpd`, `alsa-utils`, `python3`, `ffmpeg`, build tools;
2. create the `music` user and `/home/music/Music` library;
3. install the shared ALSA config (`/etc/asound.conf`) and `mpd.conf`;
4. create a Python venv and install the server + **spotdl**;
5. drop in the `go-librespot` config and OpenRC services;
6. enable & start `mpd`, `go-librespot`, and `mms-server`.

### Finish the go-librespot install

The installer can't legally bundle the binary. Download the build matching your
arch (Surface RT = 32-bit ARM → `armv6`) from
<https://github.com/devgianlu/go-librespot/releases>, then:

```sh
cp go-librespot /usr/local/bin/go-librespot
chmod +x /usr/local/bin/go-librespot
rc-service go-librespot restart
```

---

## 2. Audio → AUX jack

The RT must output through its **headphone jack**.

```sh
aplay -l                      # find the card/device for "Headphone"
```

If the headphone jack is **not** `card 0, device 0`, edit
`/etc/asound.conf` → `slave.pcm "hw:X,Y"` to match, and `ctl.!default` card.

Unmute and set a starting level (this is the **global** volume the iPhones will
control):

```sh
amixer -c 0 set Master unmute 60%
amixer -c 0 set Headphone unmute 60%
alsactl store
```

> If your card has no "Master", use the control name shown by `amixer scontrols`
> and set `MMS_ALSA_MIXER` in the service env (e.g. `PCM` or `Headphone`).

Test:

```sh
speaker-test -c2 -twav      # you should hear it on the AUX out
```

---

## 3. Make the RT a Wi-Fi hotspot (no internet needed)

```sh
sh deploy/setup-hotspot.sh
```

Defaults (edit at the top of the script first!):

- **SSID:** `ModularMusic`
- **Password:** `musicbox123`  ← **change this**
- **RT address:** `172.16.42.1` (also reachable as `http://music.local:8000`)

This installs `hostapd` + `dnsmasq` and brings the AP up at boot. The iPhones
join this network and talk only to the RT — the internet is never involved.

> **Want internet for downloads too?** Run the hotspot on one interface (e.g. a
> USB Wi-Fi dongle `wlan1`) and connect the RT's built-in Wi-Fi `wlan0` to your
> home network. The download tab then works while remotes stay on the hotspot.

---

## 4. Get music onto the RT

### Offline files (the "no internet" library)

While the RT (or your laptop) has internet, open the **Downloads** tab in the
main UI and paste a Spotify **track / album / playlist** link → **Download**.
`spotdl` fetches metadata from Spotify and downloads matching audio as `.mp3`
into `/home/music/Music`. After that it plays **fully offline, forever**.

You can also drop your own `.mp3`/`.flac` files into `/home/music/Music` and hit
**Library → Rescan**.

### Live Spotify (only when online)

Pair once while online: open Spotify on any phone/PC on the same network →
**Devices** → pick **"Surface RT Music"** (go-librespot, Spotify Connect). It
streams to the RT's AUX jack. Requires **Spotify Premium**.

---

## 5. The main UI

On the RT's touchscreen, open a browser to `http://localhost:8000` (or kiosk it
on boot). You get:

- **Now Playing** — art, scrubber, transport, **global volume**, source switch.
- **Library** — all downloaded tracks, search, play-all, rescan.
- **Downloads** — queue Spotify links, live progress.
- **Settings** — connectivity / audio / status.

> **Kiosk tip:** install a minimal browser (e.g. `chromium`) and autostart it
> fullscreen pointing at `http://localhost:8000` via your DE's autostart or an
> OpenRC local service.

---

## 6. The iPhone 5s remotes

The remote is a **native UIKit app** targeting **iOS 12** (because the 5s can't
run iOS 13 / SwiftUI).

### Build it (on a Mac)

```sh
brew install xcodegen
cd ios-remote
xcodegen generate              # creates MusicRemote.xcodeproj
open MusicRemote.xcodeproj
```

In Xcode:

1. Select the **MusicRemote** target → **Signing & Capabilities** → choose your
   Team (a **free Apple ID works** for personal sideloading).
2. Plug in the iPhone 5s, select it as the run destination, press **Run**.
3. On the phone: **Settings → General → VPN & Device Management** → trust your
   developer certificate.

> Free-account sideloads expire after **7 days**; re-run from Xcode to refresh,
> or use a paid Apple Developer account (1 year) / a tool like AltStore.

### Use it

1. Join the **ModularMusic** Wi-Fi on the iPhone.
2. Open **Music Remote**. It defaults to `172.16.42.1:8000`. Tap **⚙** to change
   the host if you customized it.
3. The remote shows the live track and lets you **play/pause, skip, scrub, and
   set volume**. Volume controls the RT's real AUX output. Both iPhones stay in
   sync via the WebSocket.

---

## 7. Verifying everything

```sh
# server up?
curl http://172.16.42.1:8000/healthz        # {"ok":true,...}

# current unified state
curl http://172.16.42.1:8000/api/state

# services
rc-service mms-server status
rc-service mpd status
rc-service go-librespot status
```

Logs: `/var/log/mms-server.log`, `/var/log/go-librespot.log`,
`/home/music/.mpd/log`.

---

## Troubleshooting

| Symptom | Fix |
|--------|-----|
| No sound on AUX | `aplay -l` → fix `hw:X,Y` in `/etc/asound.conf`; unmute with `amixer`. |
| Volume slider does nothing | Wrong mixer name. Set `MMS_ALSA_MIXER` (e.g. `Headphone`/`PCM`) in `/etc/init.d/mms-server` env and restart. |
| Spotify won't appear | Must be online + Premium; check `go-librespot` log; both must use the same ALSA `default`. |
| "offline — connect to download" | Expected when the RT has no internet. Downloads need internet; playback doesn't. |
| iPhone can't connect | Confirm it joined the hotspot, and the host in ⚙ matches the RT IP. |
| Two apps can't play at once | `asound.conf` dmix not active — both MPD and librespot must use `default`, not `hw:`. |
| 5s shows "app needs update" | Sideload expired (7-day free cert) — re-run from Xcode. |
