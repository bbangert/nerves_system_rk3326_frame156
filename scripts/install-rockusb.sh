#!/usr/bin/env bash
# Install a Nerves .fw on a FRAME156 that's in Rockchip loader mode, using
# rkdeveloptool (no root needed with the udev rule from the README).
#
#   scripts/install-rockusb.sh path/to/firmware.fw
#
# fwup writes the "complete" task for the board (RK809 or RK805) into a sparse image the size of the eMMC,
# and only the regions fwup touches are sent to the frame. Everything below
# sector 73728 except the GPT and the (empty) bootloader message at the
# start of misc (idbloader, uboot, trust, resource) is never written. The
# primary GPT goes last, so an interrupted install never leaves a Nerves
# partition table pointing at missing data.
#
# Get into loader mode with `adb reboot loader` from Android, from Nerves
# by writing "loader" to /run/reboot-param and rebooting, or by holding the
# power button while plugging in power with the USB-C cable connected.
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
FW=${1:?usage: $0 firmware.fw}
WORK=$REPO/.build/install

# Must match fwup_include/fwup-common.conf
MISC_START=32768
ENV_START=73728
ROOTFS_A_START=339968
ROOTFS_B_START=1388544
APP_START=2437120
# Stock, and never written
RESOURCE_START=40960

rkdeveloptool ld 2>/dev/null | grep -q Loader || {
  echo "The frame isn't in loader mode" >&2
  exit 1
}

mkdir -p "$WORK"

# Some builds of rkdeveloptool take rl's length in sectors, others in bytes
rkdeveloptool rl 0 2 "$WORK/probe.bin" >/dev/null
if [ "$(stat -c%s "$WORK/probe.bin")" = 1024 ]; then RL_UNIT=1; else RL_UNIT=512; fi
read_sectors() { # start count file
  : > "$3"
  rkdeveloptool rl "$1" $(($2 * RL_UNIT)) "$3" >/dev/null
  if [ "$(stat -c%s "$3")" != $(($2 * 512)) ]; then
    echo "Reading $2 sectors at $1 gave the wrong size" >&2
    exit 1
  fi
}

# The eMMC's size varies between frames. The partition table that's there,
# stock or ours, says where its backup is: in the last sector.
read_sectors 0 2 "$WORK/old-gpt.bin"
DISK_SECTORS=$(python3 -I - "$WORK/old-gpt.bin" <<'PY'
import struct, sys
gpt = open(sys.argv[1], "rb").read()
if gpt[512:520] != b"EFI PART":
    sys.exit("No partition table found on the frame")
print(struct.unpack_from("<Q", gpt, 512 + 32)[0] + 1)
PY
)
if [ "$DISK_SECTORS" -lt 60000000 ] || [ "$DISK_SECTORS" -gt 63000000 ]; then
  echo "Unexpected eMMC size: $DISK_SECTORS sectors" >&2
  exit 1
fi
BACKUP_GPT_START=$((DISK_SECTORS - 33))

# Two boards are sold as the FRAME156. The stock device tree in the resource
# partition has the PMIC that tells them apart.
read_sectors $RESOURCE_START 2048 "$WORK/resource.bin"
BOARD=$(python3 -I - "$WORK/resource.bin" <<'PY'
import sys
data = open(sys.argv[1], "rb").read()
found = [b for b in ("rk805", "rk809") if b"rockchip,%s\0" % b.encode() in data]
if len(found) != 1:
    sys.exit("Can't tell which board this is from its resource partition")
print(found[0])
PY
)
case $BOARD in
  rk805) TASK=complete.rk805 ;;
  rk809) TASK=complete ;;
esac
echo "Board: $BOARD, eMMC: $DISK_SECTORS sectors"

IMG=$WORK/emmc.img
rm -f "$IMG"
truncate -s $((DISK_SECTORS * 512)) "$IMG"
fwup -a -q -d "$IMG" -i "$FW" -t "$TASK" --unsafe

# The rootfs is the largest file in the .fw; round up to whole sectors
ROOTFS_BYTES=$(unzip -l "$FW" data/rootfs.img | awk '/data\/rootfs.img/ {print $1}')
ROOTFS_SECTORS=$(( (ROOTFS_BYTES + 511) / 512 ))
MAIN_END=$((ROOTFS_A_START + ROOTFS_SECTORS))

extract() { # name start count
  dd if="$IMG" of="$WORK/$1.bin" bs=512 skip="$2" count="$3" status=none
}
extract misc $MISC_START 36
extract main $ENV_START $((MAIN_END - ENV_START))
extract rootfs-b-head $ROOTFS_B_START 256
extract app-head $APP_START 256
extract gpt-backup $BACKUP_GPT_START 33
extract gpt-primary 0 34

write() { # name start
  echo "Writing $1 at sector $2"
  rkdeveloptool wl "$2" "$WORK/$1.bin" >/dev/null
}
write main $ENV_START
write misc $MISC_START
write rootfs-b-head $ROOTFS_B_START
write app-head $APP_START
write gpt-backup $BACKUP_GPT_START
write gpt-primary 0

# The vendor rockusb only allows reads below 32 MiB, which covers the GPT
read_sectors 0 34 "$WORK/verify.bin"
if cmp -s "$WORK/verify.bin" "$WORK/gpt-primary.bin"; then
  echo "Installed. Reboot with: rkdeveloptool rd"
else
  echo "GPT readback mismatch" >&2
  exit 1
fi
rm -f "$IMG" "$WORK"/*.bin
