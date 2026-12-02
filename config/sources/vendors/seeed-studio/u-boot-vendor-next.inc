# Shared vendor-next U-Boot: one v5 tree for all boards.
# SoC differences here; board bits (BOOTCONFIG) derive from BOARD.

function fetch_sources_tools__seeed_rkbin_official() {
	[[ "${BRANCH}" == "vendor-next" ]] || return 0
	fetch_from_repo "https://github.com/rockchip-linux/rkbin.git" "rkbin-tools-official" "branch:master"
}

function post_family_config__seeed_vendor_next_uboot() {
	[[ "${BRANCH}" == "vendor-next" ]] || return 0
	display_alert "seeed vendor-next u-boot" "rockchip-linux/u-boot @ v5 for ${BOARD}" "info"

	declare -g BOOTCONFIG="${BOARD}_defconfig"
	declare -g BOOTSOURCE="https://github.com/rockchip-linux/u-boot.git"
	declare -g BOOTBRANCH="${SEEED_NEXT_UBOOT_BRANCH:-"branch:v5"}"
	declare -g BOOTPATCHDIR="u-boot-seeed/rockchip-v5"

	case "${BOOT_SOC}" in
		rk3576)
			declare -g DDR_BLOB="bin/rk35/rk3576_ddr_lp4_2112MHz_lp5_2736MHz_v1.13.bin"
			declare -g BL31_BLOB="bin/rk35/rk3576_bl31_v1.25.elf"
			;;
		rk3588)
			declare -g DDR_BLOB="bin/rk35/rk3588_ddr_lp4_2112MHz_lp5_2400MHz_v1.24.bin"
			declare -g BL31_BLOB="bin/rk35/rk3588_bl31_v1.56.elf"
			;;
		*)
			exit_with_error "vendor-next u-boot: unsupported BOOT_SOC '${BOOT_SOC}'"
			;;
	esac

	# family RKBIN_DIR is the armbian mirror; v5 blobs come from official rkbin
	declare -g RKBIN_DIR="$SRC/cache/sources/rkbin-tools-official"
	# 6.12 kernel ships vendor wifi in-tree; harness copies would collide
	declare -g EXTRAWIFI="no"

	# SPL loads the FIT from sector 0x4000; the postprocess hook builds the pieces
	local secure_tee_make_var=""
	if [[ "${RK_OPTEE_BOOT_ENABLE:-no}" == "yes" || "${RK_SECURE_UBOOT_ENABLE:-no}" == "yes" ]]; then
		secure_tee_make_var="TEE=tee.bin"
	fi
	declare -g UBOOT_TARGET_MAP="BL31=${RKBIN_DIR}/${BL31_BLOB} ROCKCHIP_TPL=${RKBIN_DIR}/${DDR_BLOB} ${secure_tee_make_var};;idbloader.img u-boot.itb rkspi_loader.img"
}

# v5 make skips these pieces: build the FIT here (vendor generator + mkimage)
# and idbloader.img (boot_merger + rkbin INI, FlashBoot = source SPL). The
# family SPI block packs both into rkspi_loader.img.
function board_uboot_spl_blobs_postprocess() {
	[[ "${BRANCH}" == "vendor-next" ]] || return 0
	display_alert "$BOARD" "v5: two-stage postprocess (source SPL/BL31)" "info"

	cp "${RKBIN_DIR}/${BL31_BLOB}" bl31.elf
	arch/arm/mach-rockchip/make_fit_atf.sh > u-boot.its
	run_host_command_logged tools/mkimage -f u-boot.its -E u-boot.itb

	local rkboot_ini=seeed-v5.ini
	case "${BOOT_SOC}" in
		rk3576)
			cp "${RKBIN_DIR}/RKBOOT/RK3576MINIALL_V5.ini" "${rkboot_ini}"
			sed -i "s|Path1=bin/rk35/rk3576_usbplug.*|Path1=${RKBIN_DIR}/bin/rk35/rk3576_usbplug_v1.04.bin|g" "${rkboot_ini}"
			sed -i "s|FlashBoost=.*|FlashBoost=${RKBIN_DIR}/bin/rk35/rk3576_boost_v1.03.bin|g" "${rkboot_ini}"
			;;
		rk3588)
			cp "${RKBIN_DIR}/RKBOOT/RK3588MINIALL.ini" "${rkboot_ini}"
			sed -i "s|Path1=bin/rk35/rk3588_usbplug.*|Path1=${RKBIN_DIR}/bin/rk35/rk3588_usbplug_v1.11.bin|g" "${rkboot_ini}"
			# rk3588 INI has no CREATE_IDB: mkimage builds idbloader.img
			run_host_command_logged tools/mkimage -n "${BOOT_SOC_MKIMAGE}" -T rksd \
				-d "${RKBIN_DIR}/${DDR_BLOB}:spl/u-boot-spl.bin" idbloader.img
			;;
		*)
			exit_with_error "vendor-next postprocess: unsupported BOOT_SOC '${BOOT_SOC}'"
			;;
	esac
	sed -i "s|Path1=bin/rk35/.*ddr.*|Path1=${RKBIN_DIR}/${DDR_BLOB}|g" "${rkboot_ini}"
	sed -i "s|FlashData=.*|FlashData=${RKBIN_DIR}/${DDR_BLOB}|g" "${rkboot_ini}"
	sed -i "s|FlashBoot=.*|FlashBoot=./spl/u-boot-spl.bin|g" "${rkboot_ini}"
	sed -i "s|IDB_PATH=.*|IDB_PATH=idbloader.img|g" "${rkboot_ini}"
	run_host_x86_binary_logged "${SRC}/cache/sources/rkbin-tools/tools/boot_merger" "${rkboot_ini}"
	rm -f "${rkboot_ini}" bl31.elf bl31_0x*.bin u-boot.its
}
