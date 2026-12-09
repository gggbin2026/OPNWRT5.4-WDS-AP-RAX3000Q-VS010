# r25 · 6.18 组：main 原生已有 cmcc_rax3000q，这里只补 unicom_vs010。
# board-sync.py 会逐段判断 define Device/<name> 是否已存在，已存在即跳过，
# 并对「已存在但缺 DEVICE_PACKAGES」打 ::warning::（不擅自改上游定义）。
define Device/unicom_vs010
  $(call Device/FitImage)
  $(call Device/UbiFit)
  SOC := ipq5018
  DEVICE_VENDOR := CUCC
  DEVICE_MODEL := VS010
  DEVICE_DTS := ipq5018-vs010
  DEVICE_DTS_CONFIG := config@mp02.1
  BLOCKSIZE := 128k
  PAGESIZE := 2048
  IMAGE_SIZE := 59392k
  NAND_SIZE := 128m
  IMAGES += factory.ubi
  IMAGE/factory.ubi := append-ubi
  DEVICE_PACKAGES := \
	ath11k-firmware-ipq5018-qcn6122 \
	kmod-ath11k-ahb
endef
TARGET_DEVICES += unicom_vs010

define Device/cmcc_rax3000q
  $(call Device/FitImageLzma)
  $(call Device/UbiFit)
  SOC := ipq5018
  DEVICE_VENDOR := CMCC
  DEVICE_MODEL := RAX3000Q
  DEVICE_DTS := ipq5018-rax3000q
  DEVICE_DTS_CONFIG := config@mp02.1
  BLOCKSIZE := 128k
  PAGESIZE := 2048
  IMAGE_SIZE := 59392k
  NAND_SIZE := 128m
  IMAGES += factory.ubi
  IMAGE/factory.ubi := append-ubi
  # 同上：不引用 RAX3000Q 机型专属 BDF 包（上游 v25.12.6 无此包）。
  DEVICE_PACKAGES := \
	ath11k-firmware-ipq5018-qcn6122 \
	kmod-ath11k-ahb
endef
TARGET_DEVICES += cmcc_rax3000q
