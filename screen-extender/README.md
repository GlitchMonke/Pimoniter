# Screen Extender

Turns a Raspberry Pi 4 into an extra monitor for an M1 MacBook Air.

- **Mac:** menu-bar app. Click **Start Extra Screen** and a new monitor appears in macOS.
- **Pi:** flash the image once, leave it plugged in. It idles until the Mac connects, then shows the screen.

## Get the files (no Xcode needed)
1. Push this folder to a GitHub repo.
2. Repo > **Actions** > **build** > **Run workflow** (or push a tag like `v1` to get a Release).
3. Download `ScreenExtender-mac` (zip) and `pi-screen-image` (.img.xz) from the run (or the Release).

## Pi
1. Open Raspberry Pi Imager > **Choose OS > Use custom** > pick `pi-screen.img.xz`.
2. Click the settings/gear (OS customisation) to set Wi-Fi + country if not using Ethernet, and change the password.
3. Flash, put the card in the Pi 4, connect HDMI (+ Ethernet), power on.
   Default login if you skip customisation: `pi` / `screenpi` (hostname `pi-screen`).

## Mac
1. Unzip, drag `ScreenExtender.app` to Applications.
2. First open: the app is unsigned. macOS 15: try to open it, then System Settings > Privacy & Security > **Open Anyway**.
   Or run `xattr -cr /Applications/ScreenExtender.app`.
3. Click the monitor icon in the menu bar > **Start Extra Screen**. Allow **Screen Recording** and **Local Network** when asked
   (after allowing Screen Recording, quit and reopen the app once).
4. The "Pi Screen" display appears in System Settings > Displays; drag windows onto it.

## Troubleshooting (Pi)
`ssh pi@pi-screen.local` then `journalctl -u screen-receiver -f`.
Test the decoder pipeline by hand: `gst-inspect-1.0 v4l2h264dec kmssink h264parse`.
