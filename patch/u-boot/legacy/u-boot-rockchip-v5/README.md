# U-Boot patches for the Rockchip v5 lineage

Target tree: `rockchip-linux/u-boot` @ `v5` (U-Boot **v2025.04** base +
Rockchip vendor commits, upstream-first generation).

Used by `BRANCH=vendor-next` in the `seeed-rk3576` / `seeed-rk3588` families
(wired in the board conf `post_family_config__*_use_mainline_uboot` hooks).

`SEEED_NEXT_UBOOT_BRANCH=branch:rk-v5-2026.09` switches the same wiring to
Radxa's fast-forward of the same lineage (`radxa/u-boot`), which carries ~85
newer commits — useful for bisecting whether a fix landed upstream of v5.

This directory starts empty on purpose: the v5 tree is a different codebase
from the 2017.09-skeleton `next-dev` branches, so the patches in
`legacy/u-boot-radxa-rk35xx/` and `legacy/u-boot-radxa-rk35xx-v2024.10/`
do NOT apply here.

Bring-up notes:

- `BOOTCONFIG` starts from the EVB defconfigs (`rk3576_defconfig` /
  `rk3588_defconfig`) — there is no `recomputer-*_defconfig` in the v5
  tree yet. Board DTS/defconfig support is to be ported here.
- The build uses the binman flow (`u-boot-rockchip.bin` +
  `u-boot-rockchip-spi.bin`), same as the mainline U-Boot path.
- BL31/DDR blobs come from the official `rockchip-linux/rkbin` checkout
  (separate cache dir `rkbin-tools-official`, fetched by the family conf's
  `fetch_sources_tools__seeed_rkbin_official` hook; `bin/rk35/` layout,
  newest-only versions). The v5-specific SPL blobs (`rk3576_spl_v5_v1.00.bin`,
  `rk3588_spl_v5_v1.00.bin`) live there too, should the boot flow need them;
  `BRANCH=vendor` keeps the `armbian/rkbin` mirror untouched.
