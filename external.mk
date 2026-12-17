# Include system-specific packages
include $(sort $(wildcard $(NERVES_DEFCONFIG_DIR)/package/*/*.mk))

# The kernel links our device trees in (CONFIG_ARM64_BUILTIN_DTB_OVERRIDE),
# so the vendor U-Boot can keep using the stock one from the resource
# partition. Build the DTBs before the kernel so the .incbin finds them.
define FRAME156_LINUX_BUILD_DTB_FIRST
	cp -f $(NERVES_DEFCONFIG_DIR)/dts/rk3326-pastigio-frame156* $(LINUX_ARCH_PATH)/boot/dts/
	$(LINUX_MAKE_ENV) $(BR2_MAKE) $(LINUX_MAKE_FLAGS) -C $(@D) rk3326-pastigio-frame156.dtb rk3326-pastigio-frame156-rk805.dtb
	rm -f $(@D)/arch/arm64/kernel/builtin_dtb.o
endef
LINUX_PRE_BUILD_HOOKS += FRAME156_LINUX_BUILD_DTB_FIRST
