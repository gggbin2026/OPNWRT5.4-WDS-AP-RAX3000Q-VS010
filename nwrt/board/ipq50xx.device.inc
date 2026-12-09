
# ── 本仓注入（第 44 次）：官方 25.12 / qosmio 25.12-nss 树内 0 命中这两台 ──
# DEVICE_PACKAGES 必须是真实包名；ATH11K_MEM_PROFILE_256M 是 .config 符号，不能写这里。
define Device/unicom_vs010
  $(call Device/FitImageLzma)
  $(call Device/UbiFit)
  SOC := ipq5018
  DEVICE_VENDOR := CUCC
  DEVICE_MODEL := VS010
  # r24：显式写 DEVICE_DTS，避免依赖上游 Device/Default 推导规则；
  # 值必须等于 board-inject.sh 注入的目标文件名（不带 .6.12 后缀）。
  DEVICE_DTS := ipq5018-vs010
  DEVICE_DTS_CONFIG := config@mp02.1
  BLOCKSIZE := 128k
  PAGESIZE := 2048
  IMAGE_SIZE := 59392k
  NAND_SIZE := 128m
  IMAGES += factory.ubi
  IMAGE/factory.ubi := append-ubi
  # ART_CALIBRATION=0：不装配本机 ART 校准切片，只用模板 BDF。
  # 🔴 R46 实机纠错：ath11k-firmware-ipq5018-qcn6122 **不含** board-2.bin，
  #    上游 ipq-wifi/Makefile 的 ALLWIFIBOARDS 也没有 cucc_vs010 / cmcc_rax3000q
  #    / cmcc_pz-l8 → 镜像天生缺 BDF，两块射频 `-12`。
  #    ✅ 由 rootfs 直供用户提供的「通用版」：
  #       files/lib/firmware/ath11k/{IPQ5018,QCN6122}/hw1.0/board-2.bin
  #       来自 openwrt/firmware_qca-wireless PR #106（PZ-L8 官方固件 501.11，
  #       2.7 布局），官方 ath11k-bdencoder 重建挂 3 个 name：
  #       variant=CMCC-PZ-L8（VS010）/ CMCC-RAX3000Q（RAX3000Q）/ 无 variant 兜底
  #       → 两台通吃。校验：python3 scripts/check-bdf.py
  #    🔴 绝不放 board.bin：5.4 QSDK 的 bdwlan.b10/.b60 是 2.5 布局，
  #       配 2.7 固件会 phyrf_bdf.c:6245 断言 → Q6 crash → 3 秒循环重启。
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
