# NeonDesk

```
  ███╗   ██╗███████╗ ██████╗ ███╗   ██╗
  ████╗  ██║██╔════╝██╔═══██╗████╗  ██║
  ██╔██╗ ██║█████╗  ██║   ██║██╔██╗ ██║
  ██║╚██╗██║██╔══╝  ██║   ██║██║╚██╗██║
  ██║ ╚████║███████╗╚██████╔╝██║ ╚████║
  ╚═╝  ╚═══╝╚══════╝ ╚═════╝ ╚═╝  ╚═══╝
            D  E  S  K
```

A live neon desk for macOS. The wallpaper breathes with the hour. Corner widgets stay out of your work. A stick figure wanders over your apps, sits, sleeps, and can sing along with whatever Spotify is playing.

Built for an Apple Silicon Mac. No accounts. No cloud of yours. Nothing private on the glass.

[Install](#install) · [Setup](#setup-and-reset) · [Companion](#the-companion) · [Privacy](#privacy) · [Source](#source) · [Roadmap](#roadmap)

---

## What you get

| | |
| --- | --- |
| **Themes that follow the clock** | Paper at dawn, Terminal through the morning, Espresso after lunch, Quiet Night, Observatory, Monsoon after midnight. Neon is manual only. |
| **Desktop widgets** | LED clock, plus optional weather for a place you choose, a Spotify chip, and a one-line note from your own local calendar file. |
| **A roaming singer** | One stick figure, on top of your apps. He walks, sits, reads, sleeps. If you turn on Spotify and a track is playing, he takes the mic and the current lyric leaves it into a thought cloud. |
| **Show mode** | Control-Option-N lifts the widgets and brightens the scene for sixty seconds. |
| **Screensaver** | The same world, on demand from the menu bar. |

Work mode keeps the animation behind your windows. Off hides everything.

---

## Install

Needs **macOS 14+**, **Apple Silicon**, and the **Xcode Command Line Tools**.

```bash
git clone https://github.com/mayankcubastion1/NeonDesk.git
cd NeonDesk
./scripts/install.sh
```

That builds the app and the screensaver, copies them to `~/Applications` and `~/Library/Screen Savers`, writes still wallpapers, and launches NeonDesk. A menu extra appears in the bar.


macOS may warn that the binary is ad-hoc signed. Build it yourself with the script above, or right-click the app and choose Open.

```bash
./scripts/uninstall.sh
```

puts your wallpaper, dock magnification, login item, and screensaver back. The originals are saved once in `~/NeonDesk/state/backup`, so reinstalling does not overwrite them; keep that folder until you uninstall. If no wallpaper backup exists, the script warns and leaves the desktop as it is. Your settings stay on disk; see [Setup and reset](#setup-and-reset) to remove them.

On recent macOS versions you may need to choose NeonDesk yourself in System Settings → Screen Saver.

---

## Setup and reset

A fresh install shows **NeonDesk** and keeps every optional feature off. On first launch an optional setup window opens. Choose **Skip** to keep those defaults, or fill in any of these:

- **Display name** — 1 to 40 characters in any script, including a single name. NeonDesk scales or wraps long names to fit the screen. The Neon theme draws names in LED dots, and uses regular type for characters its LED font does not have.
- **Weather location** — a city such as `Lisbon`, a city with a region or country such as `Springfield, Oregon`, or coordinates such as `38.72, -9.14`. Clear the field to turn weather off.
- **Optional features** — Spotify and lyrics, the Cursor chat reminder, and local notes.

Open **Settings…** in the menu bar to change them later. The wallpaper, every theme, the still images, widgets, companion, and screensaver all read the same settings and pick up changes within a few seconds.

**Reset Personalization…** in the menu bar, or **Reset…** in Settings, restores the default name and turns weather and optional features off. Your pinned theme, companion preferences, and any `transits.json` you wrote are kept.

Settings live in `~/Library/Application Support/NeonDesk/settings.json`, separately for each macOS user. To remove them completely, quit NeonDesk and delete that folder. Generated wallpapers in `~/Pictures/NeonDesk` can contain your display name, so delete those too if you want them gone.

If you are upgrading from an earlier build, your theme and companion preferences carry over and the setup window appears once so you can choose a name and turn features back on.

### Local notes

NeonDesk ships with no transit calendar. To show your own dated notes, create `~/Library/Application Support/NeonDesk/transits.json` and enable the option in Settings:

```json
[
  { "start": "2030-01-01", "end": "2030-01-31", "label": "EXAMPLE NOTE" }
]
```

Dates use your Mac's time zone, and the first matching entry is shown.

---

## The companion

He floats above Cursor, Chrome, everything. After a rest he walks to a new spot on either display, then settles. Pickup is two-dimensional: grab him and his legs dangle. Drop him and he lands, waits a few seconds, and wanders again.

| When | He |
| --- | --- |
| 05:00–08:00 | stretches |
| 08:00–13:00 | types, coffee on the floor |
| 13:00–17:00 | sits |
| 17:00–21:00 | reads |
| 21:00–23:00 | looks up |
| 23:00–05:00 | sleeps, `z` in the cloud |
| Spotify enabled and playing | sings, lyrics timed to the playhead |

Click him to play/pause, or to wake a wave if nothing is playing. When you have set a display name, he greets you by name. Menu checks:

- **Companion** — show or hide him
- **Keep in front** — over apps (default) or back on the desktop
- **Wander** — let him walk, or pin him where you dropped him

With **Spotify and lyrics** enabled, macOS asks for Automation permission on the first read. Lyrics come from [LRCLIB](https://lrclib.net), locked to Spotify’s `player position`. If a track has no synced lines, the cloud shows the title and he still sings.

---

## Themes

The hour picks the palette unless you pin one.

```
05  Paper          warm off-white
09  Terminal       one muted green
13  Espresso       dark roast
17  Quiet Night    near-black, no bars
21  Observatory    navy and thin gold
00  Monsoon        slate, weather first
    Neon           cyan / magenta — menu only
```

---

## Privacy

NeonDesk is a local menu-bar app. It does not create an account and it does not send your files anywhere. Your display name and settings are stored only on this Mac, readable only by your macOS user, and the display name is never sent over the network. With the default settings NeonDesk makes no network requests and reads no data from other apps.

Each of these is off until you turn it on in Settings:

- **Weather** — a city lookup sends the text you typed to Open-Meteo's geocoding service. While weather is on, the coordinates and time zone go to Open-Meteo about every 15 minutes. Coordinates you type skip the lookup.
- **Spotify** — title, artist, album, duration, and playhead via AppleScript on this Mac
- **Lyrics** — enabled with Spotify. Sends the track's artist, title, album, and duration to LRCLIB.
- **Reminder line** — the title of the latest Cursor chat, read from that app's local database. Bodies stay off the desktop. The title is also drawn into the still wallpapers in `~/Pictures/NeonDesk`.
- **Local notes** — read only from your `transits.json`.

Anything shown on the desktop can be seen by people near your screen or watching a screen share. Keep personal settings out of the repository; `settings.json`, `transits.json`, and `.env` files are ignored by git.

---

## Source

```
NeonDesk/
  Sources/NeonDesk/          app, widgets, companion, Spotify, weather
  Sources/NeonDeskCore/      LED face, themes, stick figure, renderer, settings
  Sources/NeonDeskSaver/     screensaver bundle
  scripts/install.sh
  scripts/uninstall.sh
  scripts/test.sh
  scripts/package.sh         builds a release ZIP with prebuilt bundles
  packaging/INSTALL.md
  Tests/                     checks for settings, fitting, weather, and install/uninstall
  build.sh
```

`swiftc` only. No Xcode project, no SwiftPM packages, no telemetry.

```bash
./build.sh
./scripts/test.sh
```

The tests run in a temporary home directory and leave your own settings alone.

---

## Roadmap

The next world is a **lobby**: more than one stick figure on the same glass, meeting in real time, reacting to each other and to the song. Wander becomes a room. That is not in this tree yet.

---

## License

[MIT](LICENSE). Mayank Sharma, 2026.
