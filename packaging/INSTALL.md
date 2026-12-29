# NeonDesk @VERSION@

> **WARNING: experimental beta preview.**
>
> - Tested only on cloud macOS 26.6 virtual machines and in macOS CI. It has **not** been verified on a physical second Mac or on macOS 14 or 15.
> - The app and screen saver are **ad-hoc signed and not notarized** by Apple, so macOS Gatekeeper will warn about them.
> - Installing changes your wallpaper, Dock, login items, and screen saver settings. Back up your Mac (for example with Time Machine) and note your current wallpaper, screen saver, and Dock settings first.

Requires an Apple Silicon Mac. The binaries target macOS 14 or later. Built from commit `@COMMIT@`.

## Install

1. Check the download in Terminal: `shasum -a 256 -c NeonDesk-@VERSION@-macos-arm64.zip.sha256`
2. Unzip the archive and keep the extracted folder. You need its `scripts/uninstall.sh` later.
3. In Terminal, go to the extracted folder and run `./scripts/install.sh`.

If macOS blocks the app, and you trust this download, open System Settings → Privacy & Security and choose **Open Anyway**. If the installer stopped, run it again afterwards.

### What installing does

- Saves your current wallpaper and screen saver configuration, Dock size and magnification, and legacy screen saver choice in `~/NeonDesk/state/backup`. Reinstalling keeps the first backup. Do not delete this folder.
- Copies `NeonDesk.app` to `~/Applications` and `NeonDesk.saver` to `~/Library/Screen Savers`.
- Writes wallpapers to `~/Pictures/NeonDesk` and sets one as your desktop picture.
- Turns on Dock magnification at size 64 and restarts the Dock.
- Starts NeonDesk, which adds itself as a login item.

An optional setup window opens on first launch. Choose **Skip** to keep the defaults. Weather, Spotify and lyrics, the Cursor reminder, and local notes stay off until you enable them in **Settings…** from the menu bar.

### Screen saver

On macOS 26 the installer does not make NeonDesk the active screen saver. Choose NeonDesk yourself in System Settings (under Screen Saver, or Wallpaper on newer versions). Until then, **Start Screensaver** in the menu opens your current screen saver.

## Uninstall

From the extracted folder, run `./scripts/uninstall.sh`.

- Quits NeonDesk, removes its login item, and deletes the installed app and screen saver.
- Restores the wallpaper and screen saver configuration saved at install time. Any wallpaper or screen saver changes you made while NeonDesk was installed are undone.
- Restores the saved Dock size and magnification.
- If a backup is missing or cannot be restored, prints a warning, exits with an error, and does not substitute another wallpaper.

Your settings in `~/Library/Application Support/NeonDesk`, preferences in `~/NeonDesk/state`, and images in `~/Pictures/NeonDesk` are kept. Delete those folders yourself after uninstalling if you want them gone. macOS may keep a disabled background-item record for NeonDesk.

## License

MIT. See `LICENSE`.
