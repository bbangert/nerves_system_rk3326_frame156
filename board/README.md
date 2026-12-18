# board/

`rk-kernel.dtb` is the stock Android device tree from unit 1's
`resource` partition (firmware FrameO.DP105F.v2026010414). It goes into the
Rockchip resource image in each Nerves boot image, because the vendor U-Boot
builds its own drivers (PMIC, logo display) from the boot image's device tree
and misbehaves without one. The Linux kernel uses its built-in device trees
(dts/) and only looks at the PMIC in this one, to pick between them.

`rk-kernel-rk805.dtb` is the same for the board with an RK805 PMIC, from unit
3 (firmware FrameO.DP105F.v2026051219). See docs/rk805-board.md.

Units with other panels have their own stock device tree (for example
unit 2's 1366x768 panel). U-Boot only uses the panel timings for its boot
logo, so the wrong ones at worst garble the logo before Linux takes over.
