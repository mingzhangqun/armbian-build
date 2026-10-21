# U-Boot patches for the Rockchip v5 lineage

Target tree: `rockchip-linux/u-boot` @ `v5` (U-Boot **v2025.04** base +
Rockchip vendor commits, upstream-first generation).

Used by `BRANCH=vendor-next` in the `seeed-rk3576` / `seeed-rk3588` families
(wired in the board conf `post_family_config__*_use_mainline_uboot` hooks).

`SEEED_NEXT_UBOOT_BRANCH=branch:rk-v5-2026.09` switches the same wiring to
Radxa's fast-forward of the same lineage (`radxa/u-boot`), which carries ~85
newer commits — useful for bisecting whether a fix landed upstream of v5.

This directory is a different codebase from the 2017.09-skeleton `next-dev`
branches, so the patches in `legacy/u-boot-radxa-rk35xx/` and
`legacy/u-boot-radxa-rk35xx-v2024.10/` do NOT apply here.

## Layout

Follows the production `legacy/u-boot-radxa-rk35xx` convention: shared fixes
sit at the top level and apply to every board built from this patch dir;
board-specific fixes go into the `board_<board>/` subdirectories, which the
patching engine (`lib/tools/patching.py`) applies automatically after the
common set when the BOARD matches — no registration needed. Board patch
filenames do not repeat the board name; the directory carries it.

```
0000.patching_config.yaml        overlays: defconfig -> configs/,
                                 dt_upstream_rockchip -> dts/upstream/src/arm64/rockchip/,
                                 dt_uboot -> arch/arm/dts/
0001..0011-*.patch               common (applied for both rk3576 and rk3588)
board_recomputer-rk3576-devkit/  rk3576-only patches
board_recomputer-rk3588-devkit/  rk3588-only patches
defconfig/                       per-board defconfigs (incl. -usbplug variants)
dt_upstream_rockchip/            board DTS (copied, not patched)
dt_uboot/                        board -u-boot.dtsi (copied, not patched)
```

Note: `board_recomputer-rk3588-devkit/0001` (distro env), `0003`
(SYS_CONFIG_NAME default) and `0005` (fdtoverlay_addr_r) patch SoC-level
files (`include/configs/rk3588_common.h`,
`arch/arm/mach-rockchip/rk3588/Kconfig`). They live in the board dir because
only this board needs them today; a future rk3588 board in this patch dir
should move them up to the common set.

## Status

- **rk3576 devkit ported and board-verified** (2026-10-19/20; see the
  workspace doc `RK3576-vendor-next-u-boot升级方案与变更记录.md` §四③④⑤⑥):
  `defconfig/recomputer-rk3576-devkit_defconfig` +
  `dt_upstream_rockchip/rk3576-recomputer-rk3576-devkit.dts` (mainline
  v2026.07 board DTS with display/audio/thermal stripped — the v5
  rk3576.dtsi predates those SoC nodes) +
  `dt_uboot/...-u-boot.dtsi` (fixes the adc-keys press threshold carried
  from the Radxa BSP DTS, and writes back the sfc0 flash@0 NOR compatible
  that the vendor SoC dtsi overrides).
- **rk3588 devkit ported and board-verified** (2026-10-21, r22/r23; see
  `RK3588-SPI启动排查与修复记录.md`):
  `defconfig/recomputer-rk3588-devkit_defconfig` +
  `dt_upstream_rockchip/rk3588-recomputer-rk3588-devkit.dts` +
  `dt_uboot/rk3588-recomputer-rk3588-devkit-u-boot.dtsi`. Same approach as
  rk3576, with SoC/board values aligned to the 3588 production loader
  (DRAM base 0x0, EVB memory layout; boot_targets read back from
  `3588-no-sec-rkspi_loader.img`; adc-keys 100000 uV from the production
  dts; SFC NOR at 80MHz). Board-dts trims vs the v2026.07 base: display
  (vop/hdmi0+1/hdmi_rx/hdptxphy/dp0 — absent from the v5 rk3588.dtsi
  chain), NPU/gpu/pd labels, pcie2x1l0 (ETH1) and pcie2x1l1 (M.2 x1) —
  the SoC u-boot.dtsi re-declares only pcie2x1l2 (ETH0). dtc resolves
  labels in file order, so the &sfc/&pcie2x1l2 blocks and the ethernet0
  alias live in the board -u-boot.dtsi; the i2c aliases are pinned there
  too (fixes the bus-number drift that broke the EEPROM probe).

## Build outputs

The eMMC/SD image is binman's `u-boot-rockchip.bin` (dd to offset 32k). The
SPI deliverable is deliberately NOT binman's `u-boot-rockchip-spi.bin` (a
discarded intermediate): the family `rockchip64_common.inc::
uboot_custom_postprocess` builds the production parted-GPT
`rkspi_loader.img` instead — same method and layout as the shipping vendor
branch (GPT: idbloader@0x8000 / vnvm@0x380000 / uboot_env@0x3f8000 / uboot
FIT@0x800000), with only the blob versions differing. The u-boot deb
therefore carries `u-boot-rockchip.bin`, `rkspi_loader.img` and
`spl_loader_maskrom.bin` (boot_merger loader with the source-built NOR
usbplug embedded), matching the production deb contents. The env lives in
the GPT `uboot_env` partition at 0x3f8000/32KiB (`CONFIG_ENV_SIZE/OFFSET` +
`fw_env.config`), and the Maskrom recovery path uses the `-usbplug`
defconfigs below.

## Common patches (0001–0011)

All verified with `git apply` against the pristine v5 checkout; details in
the workspace doc `RK3576-vendor-next-u-boot升级方案与变更记录.md` §四②③④⑤:

- 0001 backports mainline's `select BINMAN if SPL_OPTEE || SPL` on
  ARCH_ROCKCHIP (BINMAN is a prompt-less symbol: defconfig/
  scripts/config values are dropped, only a Kconfig select works).
- 0002 drops the atoi prototype from include/stdlib.h (breaks under the
  LWIP atoi macro; mainline removed it).
- 0003 marks vendor bootm.c's bootm_image_populate_dtb __maybe_unused
  (compiled out under mainline-style configs, -Werror=unused-function).
- 0004 backports mainline's sf_dataflash.c size_t printf fixes.
- 0005 keeps the control dtb unstripped (the vendor dts/Makefile runs
  SPL-style bootph fdtgrep on it, which removes the /binman node and
  every non-bootph device from the dtb u-boot proper runs with).
- 0006 restores the classic distro boot environment (bootcmd =
  "run distro_bootcmd", BOOT_TARGET_DEVICES SD-first, BOOTENV) — the
  vendor headers leave bootcmd empty for mainline-style configs and the
  OTA tooling requires the distro_bootcmd env entries. The rk3588 SoC
  half ships as `board_recomputer-rk3588-devkit/0001`.
- 0007 accepts the zero-terminated script size table in booti (the
  vendor mkimage writes 0; mainline only accepts -1).
- 0008 skips the SPL bootdev FDT injection in `spl_perform_fixups` (the
  v5 rockchip override deadloops once the SFC device is bound).
- 0009 clears the SFC DLL on init (the SPL tuning window survives the
  controller reset and corrupts proper-stage JEDEC reads at lower clocks).
- 0010 makes the distro macros setenv devtype/devnum (bare assignments
  only create shell locals, get shadowed by the vendor env preseed under
  the old hush parser, and NULL-deref the vendor bootm path).
- 0011 runs rockchip_setup_serial_number before rockchip_setup_macaddr in
  board_late_init (cpuid# must be filled from OTP before the MAC derives
  from it).

## Board patches

- `board_recomputer-rk3576-devkit/0001`: enable sfc0 + NOR on the rk3576
  EVB dts for the usbplug build (Maskrom SPI-NOR recovery).
- `board_recomputer-rk3588-devkit/0001`: the rk3588 half of the classic
  distro boot env (BOOT_TARGET_DEVICES/BOOTENV in rk3588_common.h).
- `board_recomputer-rk3588-devkit/0002`: enable SFC SPI-NOR on the rk3588
  EVB dts for the usbplug build (delete + recreate the single CS0 NOR —
  with both flash candidates the recovery scan bound the empty CS1).
- `board_recomputer-rk3588-devkit/0003`: default SYS_CONFIG_NAME to
  rk3588_common (prompt-less symbol; mainline-style ports would otherwise
  end up with an empty SYS_CONFIG_NAME and fail to compile).
- `board_recomputer-rk3588-devkit/0004`: cap the usbplug's EVB eMMC to
  HS200 (upstream EVB dts asks for HS400-ES, which this board's eMMC never
  negotiates under the v5 driver stack; production uses hs200).
- `board_recomputer-rk3588-devkit/0005`: move fdtoverlay_addr_r to
  0x08200000 (the upstream 0x02000000 lands inside the loaded kernel Image
  and corrupts its .BTF section when boot.scr stages dtbos — production
  value, see boot.cmd).

## Defconfigs

The defconfigs carry the v5-specific values: RSA key sizes (0x200/0x10/
0x20 — the vendor Kconfig added these hex symbols with no defaults and
syncconfig hangs on empty values), `SYS_SPI_U_BOOT_OFFS=0x800000` (SPL
reads the FIT from the GPT "uboot" partition of the production
rkspi_loader.img layout), MISC_INIT_R/ANDROID_AB/ROCKCHIP_VENDOR_PARTITION
off + DM_HASH/HASH_SOFTWARE/DISTRO_DEFAULTS on (vendor-tree alignment; see
the doc). The rk3588 defconfig adds `ROCKCHIP_EMMC_IOMUX=y` (the eMMC GRF
IOMUX rewrite is gated behind it on the v5 tree, and with SPI boot nothing
else reuses the eMMC pins), explicit `# CONFIG_SPL_AB is not set` (SPL_AB
misreads the SPI flash handle as a blk device) and
`SPL_SYS_MALLOC_F_LEN=0x400000` (the OTA FIT needs >1MB of early malloc).
The `-usbplug` variants fork the stock single-stage v5 usbplug defconfig
with SFC/SPI-NOR (ZB25LQ128) support and 64K erase blocks, replacing the
2017.09 base+overlay two-stage flow.

## Blobs

BL31/DDR blobs come from the official `rockchip-linux/rkbin` checkout
(separate cache dir `rkbin-tools-official`, fetched by the family conf's
`fetch_sources_tools__seeed_rkbin_official` hook; `bin/rk35/` layout,
newest-only versions). The v5-specific SPL blobs (`rk3576_spl_v5_v1.00.bin`,
`rk3588_spl_v5_v1.00.bin`) live there too, should the boot flow need them;
`BRANCH=vendor` keeps the `armbian/rkbin` mirror untouched.

## Patch numbering

Renumbered on 2026-10-21 to close the gaps left by removed debug/transition
patches and to split board-specific fixes into `board_*` subdirectories
(following the production `legacy/u-boot-radxa-rk35xx` layout):

| old (flat) | new |
|---|---|
| 0001–0008 | 0001–0008 (unchanged) |
| 0010-rockchip-sfc-clear-dll-on-init | 0009 |
| 0011-distro-setenv-devtype-devnum | 0010 |
| 0012-evb-enable-sfc0-nor-for-usbplug | board_recomputer-rk3576-devkit/0001 |
| 0013-rockchip-setup-serial-before-macaddr | 0011 |
| 0014-rockchip-rk3588-restore-classic-distro-boot-env | board_recomputer-rk3588-devkit/0001 |
| 0015-rk3588-evb-enable-sfc-nor-for-usbplug | board_recomputer-rk3588-devkit/0002 |
| 0016-rockchip-rk3588-default-sys-config-name | board_recomputer-rk3588-devkit/0003 |
| 0018-rk3588-evb-usbplug-cap-emmc-to-hs200 | board_recomputer-rk3588-devkit/0004 |
| 0019-rockchip-rk3588-fix-fdtoverlay-addr-collision | board_recomputer-rk3588-devkit/0005 |

(The old 0009 transition-bootcmd and 0017 debug-probe patches were deleted
/ never landed and have no successor.)
