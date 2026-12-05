
# VS010-5.4 r29.65n · CMCC MR3000D-CI（fork 仓库原生 Device 名，非 3000Q 复用）
# 来源 reference/upstream/flyfish-h3c-nss-6.18/ipq50xx.mk:139-153：
#   DEVICE_MODEL := MR3000D-CI / DEVICE_DTS_CONFIG := config@mp03.3-m1
#   IMAGE_SIZE := 59392k / DEVICE_PACKAGES := ... ipq-wifi-cmcc_mr3000d-ci
# 🔴 5.4 线适配（不动编译链业务脚本）：
#   · SOC := ipq5000（本树 32-bit arm / ipq50xx_arm，不是 qualcommax arm64）
#   · DEVICE_DTS_CONFIG 沿用本树 config@mp02.1：mp03.3-m1 只存在于 6.18 的 its
#   · IMAGES 沿用 VS010 的 nand-factory.ubi；不写 IMAGE_SIZE（按 16 分区 UBI 档）
#   · DEVICE_DTS 显式给出，避免 device 名含 '-' 时默认推导歧义
# 512M 由 .config.3000d-ci 的 CONFIG_ATH11K_MEM_PROFILE_512M 驱动，不在这里。

define Device/cmcc_mr3000d-ci
  $(call Device/FitImage)
  $(call Device/UbiFit)
  SOC := ipq5000
  DEVICE_VENDOR := CMCC
  DEVICE_MODEL := MR3000D-CI
  DEVICE_DTS := ipq5000-mr3000d-ci
  BLOCKSIZE := 128k
  PAGESIZE := 2048
  DEVICE_DTS_CONFIG := config@mp02.1
  IMAGES := nand-factory.ubi
  DEVICE_PACKAGES := \
	ath11k-firmware-ipq5018 \
	ath11k-firmware-qcn6122 \
	ipq-wifi-cmcc_mr3000d-ci
endef
TARGET_DEVICES += cmcc_mr3000d-ci

