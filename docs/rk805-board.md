# The RK805 board

Some FRAME156 units have another board: an RK805 PMIC instead of the RK809,
and 2 GB of RAM. These are the differences, read from its stock firmware.
**Status:** installed and running: screen, touch, GPU, sound, DDR at 666 MHz,
accelerometer, Wi-Fi and updates over Wi-Fi all work. So does falling back:
a new slot restarted before it was validated left the frame on the old slot,
with its metadata put back. The light sensor isn't fitted on the frame tested.

## Identity
Both: ro.product.model=FRAME156, brand Pastigio, same DT model string.
Stock builds: v2026010414 (RK809) / v2026051219 (RK805). Model name can't tell
them apart. Reliable: /i2c@ff180000/pmic@20 (RK809) vs /i2c@ff180000/rk805@18.

## Same
RK3326, GPU, eMMC controller, partition starts p1-p15, stock U-Boot 2017.09 /
4.4.138, DDR init V2.06, reboot modes, RK915 Wi-Fi, LT8911EXB at 0x29,
accelerometer 0x4c (mc3230 driver), i2s1, backlight pwm1 + GPIO3_C0,
panel stbyb GPIO3_C4, bridge reset GPIO3_C5, touch IRQ GPIO0_B3, PMIC IRQ GPIO0_B2.

## Different (RK809 board -> RK805 board)
| | RK809 | RK805 |
|---|---|---|
| PMIC | 0x20 | 0x18, mainline rk8xx driver (already in our kernel config) |
| DCDC1 / DCDC2 | logic / arm | **arm / logic (swapped)**; ramp 12500 |
| DCDC3 / DCDC4 | ddr / 3.0V | ddr / 3.0V |
| LDOs | 9 | LDO1 1.8 soc, LDO2 3.0, LDO3 0.9 |
| vcc3v3_lcd | PMIC switch | fixed, GPIO3_C7 high |
| vcc5v0_host | PMIC switch | fixed, GPIO3_A4 high |
| vcc_sd | LDO6 | fixed, GPIO3_B7 low |
| io-domains | see dts | vccio1/2/4/5 + pmuio1/2 = vcc_3v0, vccio3 = LDO2 3.0V (was 1.8V) |
| Bridge bus | i2c2 | i2c1, 100 kHz |
| Panel enable | - | GPIO3_A5 high |
| DSI timing | 152.6 MHz, h 140/40/140, v 20/10/30 | 128 MHz, h 140/32/138, v 20/6/34 (fp/sync/bp) |
| Backlight PWM | 1 kHz | 20 kHz |
| Touch | reset GPIO3_C2, _HuiY | reset GPIO3_C6, _1920x1080 (4851 entries, sha256 faa9cce7...), axes revert_x=1 revert_xy=1 revert_y=0 |
| Audio | RK809 codec, amp GPIO3_C3 | CS4344 DAC (pcm5102a driver, patch 0017), bitclock inverted, GPIO3_A0 amp, GPIO2_C6 supply |
| Wi-Fi power | GPIO0_A1 | GPIO0_A2, plus vbat GPIO3_A3 active low; 32k = RK805 clkout2 |
| RTC | RK809 | RK805's (stock disables it and lists an unbound hym8563@51); keeps time here |
| RAM | 1 GB, DDR 400 MHz | 2 GB, DDR 666 MHz only |
| Extra | | light sensor on saradc 0 (ls_adc), volume keys on saradc 2 |

## Watch out
- U-Boot needs the board's own stock DT in the boot image's second stage, so
  one boot image can't serve both boards. The kernel Image can: it carries both
  DTBs and picks by the PMIC in the tree U-Boot passes (patch 0006).
- Apps that set the DDR rate should write the highest of the DMC's
  `available_frequencies`, not a fixed 400 MHz.
- The eMMC is 61071360 sectors, 8192 more than the RK809 unit's.
  scripts/install-rockusb.sh reads the size from the frame.
- Both boards have the same nerves_fw_platform. Updates tell them apart only
  by the U-Boot variable `frame156_board`. The install writes it, and every
  boot puts it back from the board the kernel found if it's missing or wrong
  (frame156-preinit). An update counts a frame without it as the RK809 board;
  an RK805 frame given the RK809 boot image stops in U-Boot's loader mode,
  and after a power cycle starts the old slot again.

## Test kernel without root

Loader mode (hold the power button while plugging in power) allows writes
anywhere but reads only below 32 MiB, so back up first through
`adb reboot ums`, which needs no root.

Build with `STOCK_RESOURCE` set to this board's own resource partition, then
write `recovery.img` to the recovery partition (sector 217088). Don't go
through Android to start it: `/system/bin/install-recovery.sh` puts the stock
recovery back. Put `boot-recovery` 16 KiB into misc (sector 32800)
instead: that's where this U-Boot looks for images older than Android 10. U-Boot then boots recovery until that's cleared, which the test
initramfs does. If the kernel hangs before that, go back to loader mode and
zero the 4 sectors from 32800.

## Touch reset command

The GSL3676 here never acknowledges the reset command (`0xE0 = 0x88`); every
later write is accepted. Mainline `silead` gave up there with "Registers clear
error -6". The vendor driver ignores the result, so
`patches/linux/0016-Input-silead-ignore-a-missing-ACK-for-the-reset-command.patch`
does the same for that one write. Confirmed on the board: no errors, no
ghost touches, and the directions and range in the device tree are right.

## Sound

A CS4344 DAC on I2S1, with no control port and so no hardware volume. The
`pcm5102a` driver covers it (patch 0017). The amplifier enable is GPIO3_A0, the
DAC supply GPIO2_C6, and stock inverts the bit clock. Tested at 48 and
44.1 kHz, with left and right correct; 44.1 kHz needs patch 0018, which lets the
master clock follow the rate.

`EXTRA_FILES=<dir> scripts/build-test-kernel.sh` adds modules, firmware and
tools to the test image.

## CPU, GPU and DDR rates

Compared with the RK809 board's stock device tree:

- CPU: the same table, voltages and limits. We keep mainline's 600-1296 MHz
  steps, whose voltages are stock's for the slowest chip grade. Stock's 1416 and
  1512 MHz entries carry the same clock-driver cap as on the RK809 board.
- GPU: the same table. Stock's 520 MHz entry can't be divided from GPLL
  (1200 MHz), NPLL (1188 MHz) or the 480 MHz USB clock, so 480 MHz is the top.
- DDR: the loader starts at 333 MHz on both (dpll 664 MHz is twice the DDR
  clock). Stock then runs 400 MHz on the RK809 board and 666 MHz here, always.
  786 MHz is disabled. `ddr_timing` is identical, and so is BL31
  (v2.3-332-g7af4354ca). vdd_logic at 666 MHz: 1050/1000/975/950 mV for grades
  L0-L3; we use 1050 mV.
- The stock kernel picked the plain RK3326 tables, not the PX30S ones.
- Tested at 666 MHz: 3 passes over 1 GB without an error, vdd_logic steady at
  1050 mV, 62 C at the hottest. Copies run at 1070 MiB/s, against 589 at 333 MHz.
