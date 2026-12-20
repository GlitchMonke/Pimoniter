#!/bin/bash
# Runs inside the Raspberry Pi OS Lite image at build time (also works on a live Pi with sudo).
set -euxo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
export DEBIAN_FRONTEND=noninteractive

apt-get update
apt-get install -y --no-install-recommends \
  gstreamer1.0-tools gstreamer1.0-plugins-base gstreamer1.0-plugins-good \
  gstreamer1.0-plugins-bad avahi-daemon python3

# receiver + discovery
install -d /opt/screen-receiver
install -m 755 "$SRC/pi/receiver.py" /opt/screen-receiver/receiver.py
install -m 644 "$SRC/pi/screen-receiver.service" /etc/systemd/system/screen-receiver.service
install -d /etc/avahi/services
install -m 644 "$SRC/pi/avahi-screen.service" /etc/avahi/services/screen.service
systemctl enable screen-receiver.service avahi-daemon.service ssh.service || true

# hostname -> pi-screen.local
echo "pi-screen" > /etc/hostname
sed -i 's/raspberrypi/pi-screen/g' /etc/hosts || true

# default login so first boot has no setup wizard (change it, or use Raspberry Pi Imager's settings)
id pi >/dev/null 2>&1 || useradd -m -s /bin/bash -G sudo,adm,video,render,input,netdev,plugdev pi
echo 'pi:screenpi' | chpasswd

# quiet, clean idle screen
BOOT=/boot/firmware
[ -f "$BOOT/cmdline.txt" ] || BOOT=/boot
if [ -f "$BOOT/cmdline.txt" ]; then
  sed -i 's/$/ quiet loglevel=3 vt.global_cursor_default=0 consoleblank=0/' "$BOOT/cmdline.txt"
  grep -q '^disable_splash' "$BOOT/config.txt" || echo 'disable_splash=1' >> "$BOOT/config.txt"
else
  echo "WARNING: boot partition not found, skipped cmdline/config tweaks"
fi
