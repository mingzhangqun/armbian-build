# Thin wrapper that enables Seeed Studio's external Armbian extension
# (currently used by the reComputer RK35xx boards).
#
# The actual extension lives in an external repository:
#   https://github.com/Seeed-Studio/seeed_armbian_extension
# This wrapper fetches it at the pinned ref below and enables its
# entrypoint, which cascades into the sub-extensions (OTA support, disk
# encryption, security hardening, U-Boot postprocess) based on the
# OTA_ENABLE / CRYPTROOT_ENABLE / RK_* build variables.
#
# Two ways to enable it:
#   - Armbian CI and generic users: ENABLE_EXTENSIONS=seeed-extension
#     (registered in armbian.github.io release-targets/targets-extensions.map)
#   - Legacy switch kept for Seeed's own builds and documentation:
#     ENABLE_SEEED_RK_EXTENSION=yes; the board family config bridges to
#     this wrapper.
#
# The external repo is pinned to a fixed tag (not a moving branch) so build
# hashing stays deterministic: a given armbian/build revision always resolves
# to the same extension content. Bump the pin via a regular PR when Seeed
# cuts a new release tag.
SEEED_EXTENSION_REPO="https://github.com/Seeed-Studio/seeed_armbian_extension"
# TEMP VALIDATION PIN (2026-10-23): dev-branch tip ea7e7c2 — carries the
# multi-disk boot anchoring fixes (f98b2fe rootfs-stage hooks to SDCARD,
# 63ad537 bind-userdata consumes the anchored ROOT + boot anchor record,
# ed6aacb zz-seeed-mount-boot initramfs /boot mount). Matches the 1021
# production image state. Revisit before cut: tag or keep commit-pinned.
SEEED_EXTENSION_REF="commit:ea7e7c2bddb3c5c7d259e4c7a25d707c4dcecc2b"

# Board-family hooks (post_family_config__recomputer_stage_kernel_patches
# and friends) check this variable to gate Seeed-specific behavior; export
# it before anything else.
export ENABLE_SEEED_RK_EXTENSION="yes"

# GITHUB_SOURCE is only set (readonly) by do_main_configuration, which runs
# after board config sourcing: under the legacy ENABLE_SEEED_RK_EXTENSION
# bridge this wrapper is sourced while GITHUB_SOURCE is still empty, and
# fetch_from_repo's URL rewriting would strip the URL to '/Seeed-Studio/...'.
# Default it only when empty; when already set (readonly, extension-manager
# path) the assignment is skipped so it can't fail.
if [[ -z "${GITHUB_SOURCE:-}" ]]; then
	GITHUB_SOURCE="https://github.com"
fi

# Don't fetch during config-dump-json (CONFIG_DEFS_ONLY=yes). The board×branch
# inventory runs many config dumps in parallel; a real git fetch here has no tree
# to feed yet and races on the global git config (`git config --global --add
# safe.directory ...` -> exit 128), which then breaks the whole inventory -- the
# same reason other extensions (e.g. sophgo-sg200x-aic8800, gateway-dk-ask) skip
# fetching in this mode. Reuse the cached clone if one is present so the config
# dump still sees the extension; with no cache yet, skip it for the dump. The
# repo is fetched for real on an actual build.
seeed_ext_enable="yes"
if [[ "${CONFIG_DEFS_ONLY}" == "yes" ]]; then
	if [[ -e "${SRC}/cache/sources/seeed_armbian_extension/.git" ]]; then
		display_alert "seeed-extension" "config-dump-json: reusing cached clone, skipping fetch" "debug"
	else
		display_alert "seeed-extension" "config-dump-json: no cached clone, skipping fetch and enable" "debug"
		seeed_ext_enable="no"
	fi
else
	fetch_from_repo "${SEEED_EXTENSION_REPO}" "seeed_armbian_extension" "${SEEED_EXTENSION_REF}"
fi

if [[ "${seeed_ext_enable}" == "yes" ]]; then
	SEEED_EXT_DIR="${SRC}/cache/sources/seeed_armbian_extension"
	mkdir -p "${SRC}/extensions"
	ln -sf "${SEEED_EXT_DIR}" "${SRC}/extensions/seeed_armbian_extension"

	# vendor-next (v5 u-boot tree): adapt the pinned extension's
	# rk-uboot-postprocess.sh via the patch files in extensions/files/:
	# - seeed-ext-usbplug-v5.patch: the pinned usbplug prebuild targets the
	#   2017.09 two-stage defconfig that the v5 tree does not carry; fork to
	#   the v5 single-stage <board>-usbplug defconfig (with SPI NOR recovery),
	#   and use the official-rkbin V5 ini layout for the rk3576 spl_loader.
	# - seeed-ext-rk3588-v5-usbplug-path.patch: the rk3588 spl_loader hook
	#   references the armbian/rkbin mirror layout (rk35/...); vendor-next
	#   points RKBIN_DIR at the official repo (bin/rk35/... prefix).
	# The extension cache is root-owned, so this only applies where writable
	# (i.e. inside the build container, running as root); it is a no-op on the
	# host-side config-dump passes. Idempotent via git reset + patch -N.
	ext_target_script="${SEEED_EXT_DIR}/rk-uboot-postprocess/rk-uboot-postprocess.sh"
	if compgen -G "${SRC}/extensions/files/seeed-ext-*.patch" >/dev/null && [[ -w "${ext_target_script}" ]]; then
		# reset the cached working tree to the pristine tag first so the
		# patches always apply cleanly; no-op on the read-only host-side
		# passes.
		git -C "${SEEED_EXT_DIR}" checkout -- . >/dev/null 2>&1 || true
		for ext_patch in "${SRC}"/extensions/files/seeed-ext-*.patch; do
			if patch -p1 -N -r - -d "${SEEED_EXT_DIR}" -i "$ext_patch" >/dev/null 2>&1; then
				display_alert "seeed-extension" "applied $(basename "$ext_patch") to rk-uboot-postprocess" "debug"
			fi
		done
	fi
	enable_extension "seeed_armbian_extension"
fi
unset seeed_ext_enable ext_target_script ext_patch
