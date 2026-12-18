# Changelog

## Unreleased

* LT8911EXB bridge: check that the eDP link came up, and reset the chip and
  set it up again (up to 3 tries) if not. A failed link used to leave the
  panel black with its backlight on until the next display restart
* Device tree for FRAME156 boards with an RK805 PMIC. The kernel
  carries both and picks by the PMIC in the stock device tree
* `silead` touch driver: accept a chip that does not acknowledge its reset
  command, as on the RK805 board
* Sound through the RK805 board's CS4344 DAC
* One firmware for both boards: `scripts/install-rockusb.sh` reads which one
  the frame has, and updates keep to it. It also reads the eMMC's size from
  the frame. Every boot records the board again if that's missing or wrong
* DDR at up to 666 MHz on the RK805 board, stock's rate

## v0.2.0

* Fix Wi-Fi failing under load: the RK915 driver batched twice as many
  frames per command as the stock driver, so writes failed with `-EBUSY`
  and the chip's firmware restarted 12-18 times a minute. It now uses the
  stock limits (8 frames per command, 32 in flight)
* `schedutil` is the default CPU governor (was `performance`), so the CPU
  idles at 600 MHz and ramps up to 1296 MHz under load. 1296 MHz is this
  chip's real top speed: stock's 1416/1512 MHz are clamped to 1296 MHz
* DDR rate scaling (PX30 DMC through BL31) with the board's stock DDR
  timings. Starts at the loader's 332 MHz with the `userspace` governor;
  400 MHz (the stock rate) speeds up full-screen GPU blends
* Plane alpha and zpos on the display controller, so the overlay plane can
  crossfade over the primary plane at 60 Hz without the GPU
* Fix power domains zeroing their QoS registers on the first power-up (the
  GPU ran at bus priority 0)
* Example app switches DDR to 400 MHz once the firmware has validated
* `scripts/extract-touch-fw.py` finds the touch firmware by panel name, so
  it works with any stock kernel build and with the boot and recovery
  partitions too; `--list` shows the panel configs. The README walks
  through backing up, checking the panel and extracting
* The Hex package no longer includes a locally extracted touch firmware
* After a failed trial falls back to the previous firmware, the U-Boot
  environment is put back at boot (`reconcile` in `ops.fw`, run by
  `frame156-preinit`). Before, `Nerves.Runtime.firmware_valid?/0` reported
  the old, validated firmware as unvalidated until something validated it
  again

## v0.1.0

Initial release.

* Linux 7.1.2 (mainline) with the ROCKNIX RK3326 config
* Boots through the stock Rockchip U-Boot, with A/B firmware updates that
  fall back automatically if the new firmware doesn't validate
* Display (1920x1080 eDP through the Lontium LT8911EXB bridge), backlight,
  touchscreen (Silead GSL3676), GPU (Mali-G31, Panfrost + Mesa), audio
  (RK809), Wi-Fi (RK915, 2.4 GHz), RTC, power key and watchdog
