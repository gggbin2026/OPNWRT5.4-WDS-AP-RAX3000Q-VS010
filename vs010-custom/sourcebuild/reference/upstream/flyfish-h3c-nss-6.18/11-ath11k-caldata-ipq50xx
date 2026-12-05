#!/bin/sh

# An empty file is what a power cut leaves behind when it hits before the
# overlay (UBIFS) has written the extracted data back: extract it again.
[ -s /lib/firmware/$FIRMWARE ] && exit 0

. /lib/functions/caldata.sh

# tplink,ex511-v2: 0:ART ships fully erased (verified 100% 0xFF). Stock reads
# ART, fails to LZMA-decompress it, and falls back to a zero-filled dummy
# (see /lib/read_caldata_to_fs.sh in the stock rootfs), so the radios run on
# board-data defaults. ath11k hard-fails if the cal file is simply absent, so
# provide the same zero-filled dummy stock ends up with. Do NOT synthesise one
# from the board data blob -- that loads but breaks scanning.

board=$(board_name)

case "$FIRMWARE" in
"ath11k/IPQ5018/hw1.0/cal-ahb-c000000.wifi.bin")
	case "$board" in
	avm,fritzbox-4050)
		/usr/bin/fritz_cal_extract -i 44 -s 0x480800 -e 0x207 \
			-l 131072 -o /lib/firmware/$FIRMWARE \
			$(find_mtd_chardev "urlader")
		wlan_mac=$(cat /proc/device-tree/chosen/macwlan)
		ath11k_patch_mac $wlan_mac 0
		ath11k_set_macflag
		;;
	cmcc,mr3000d-ci)
		caldata_extract "0:art" 0x1000 0x20000
		wlan_mac=$(mtd_get_mac_binary 0:art 12)
		ath11k_patch_mac $wlan_mac 0
		ath11k_set_macflag
		ath11k_remove_regdomain
		;;
	cmcc,rax3000q)
		# Raw extract, no MAC patch and no macflag: on this board the
		# bytes ath11k_patch_mac rewrites (0x0e-0x13) belong to the RF
		# tables, and the Q6 firmware then asserts in phyrf_reset.c on
		# both radios (wmi unified ready -110). The stock firmware
		# loads the blob unchanged. Found by ruoshui66697/openwrt-main-
		# cmcc-rax3000q-618nss. The radios get their MACs from ath11k.
		caldata_extract "0:art" 0x1000 0x20000
		;;
	cucc,vs010)
		caldata_extract "0:art" 0x1000 0x20000
		wlan_mac=$(mtd_get_mac_binary "0:art" 0xc)
		ath11k_patch_mac $wlan_mac 0
		ath11k_set_macflag
		;;
	cudy,p5)
		caldata_extract "0:art" 0x1000 0x20000
		wlan_mac=$(get_mac_binary "$(find_mtd_chardev bdinfo)" 0xde00)
		ath11k_patch_mac "$wlan_mac" 0
		ath11k_set_macflag
		;;
	elecom,wrc-x3000gs2|\
	elecom,wrc-x3000gst2|\
	iodata,wn-dax3000gr|\
	zyxel,scr50axe)
		caldata_extract "0:art" 0x1000 0x20000
		wlan_mac=$(mtd_get_mac_ascii 0:appsblenv wifi0)
		ath11k_patch_mac $wlan_mac 0
		ath11k_set_macflag
		;;
	glinet,gl-b3000)
		caldata_extract "0:art" 0x1000 0x20000
		ath11k_patch_mac $(macaddr_add $(get_mac_label_dt) 3) 0
		ath11k_set_macflag
		;;
	ruijie,rg-ma3063)
		# the board file is the stock bdwlan.b24 with only 0x45c zeroed
		# and the checksum recomputed; its frequency table matches ART.
		# 2.4 GHz not confirmed on hardware (kuncy7/openwrt-nss-edma#91).
		caldata_extract "0:art" 0x1000 0x20000
		caldata_patch_data "0000" 0x45c 0xa
		wlan_mac=$(macaddr_add $(mtd_get_mac_ascii 0:appsblenv ethaddr) 2)
		ath11k_patch_mac $wlan_mac 0
		ath11k_set_macflag
		;;
	ruijie,rg-ma3063-v3)
		# AP-MP03.5-C1 (V3), values from the dnovx port: calibration at
		# 0x1000, 2.4 GHz MAC from ART 0x6. The board file is the OEM
		# bdwlan.b23 unchanged (0x45c = 0x03, which dnovx measured on
		# hardware), so nothing is patched at 0x45c. Not confirmed on
		# our unit.
		caldata_extract "0:art" 0x1000 0x20000
		wlan_mac=$(mtd_get_mac_binary "0:art" 0x6)
		ath11k_patch_mac $wlan_mac 0
		ath11k_set_macflag
		;;
	glinet,gl-x2000)
		caldata_extract "0:art" 0x1000 0x20000
		ath11k_patch_mac $(macaddr_add $(mtd_get_mac_binary "0:art" 0x6) 2) 0
		ath11k_set_macflag
		;;
	h3c,magic-bx54-eu|\
	h3c,magic-nx30|\
	h3c,magic-nx54|\
	h3c,magic-rc3000-v1|\
	h3c,magic-rc3000-v2|\
	h3c,magic-rc3000-v3)
		caldata_extract "0:art" 0x1000 0x20000
		ath11k_patch_mac $(macaddr_add $(mtd_get_mac_ascii 0:appsblenv ethaddr) 2) 0
		ath11k_set_macflag
		;;
	hangxin,hw3000b1)
		# this unit's 0x1000 is all 0xff; stock passes it through anyway
		caldata_extract "0:art" 0x1000 0x20000
		# the stock firmware derives the Wi-Fi MACs in macinfo; the
		# +2/+3 offsets here are the usual convention, not confirmed
		ath11k_patch_mac $(macaddr_add $(mtd_get_mac_ascii 0:appsblenv ethaddr) 2) 0
		ath11k_set_macflag
		;;
	lingyan,lyw-30m)
		caldata_extract "0:art" 0x1000 0x20000
		wlan_mac=$(mtd_get_mac_binary "0:art" 0xc)
		ath11k_patch_mac $wlan_mac 0
		ath11k_set_macflag
		;;
	linksys,mr2000|\
	linksys,mr5500|\
	linksys,mx2000|\
	linksys,mx5500|\
	linksys,spnmx56)
		caldata_extract "0:art" 0x1000 0x20000
		label_mac=$(mtd_get_mac_ascii devinfo hw_mac_addr)
		ath11k_patch_mac $(macaddr_add $label_mac 1) 0
		ath11k_remove_regdomain
		ath11k_set_macflag
		;;
	linksys,mx6200)
		caldata_extract "0:art" 0x1000 0x20000
		label_mac=$(mtd_get_mac_ascii devinfo hw_mac_addr)
		ath11k_patch_mac $(macaddr_add $label_mac 2) 0
		ath11k_remove_regdomain
		ath11k_set_macflag
		;;
	mercusys,mr80x-v2)
		caldata_extract "0:art" 0x1000 0x20000
		label_mac=$(get_mac_binary "/tmp/tp_data/default-mac" 0)
		[ -n "$label_mac" ] && ath11k_patch_mac "$(macaddr_add "$label_mac" -1)" 0
		ath11k_set_macflag
		;;
	netgear,wax630e)
		caldata_extract "0:art" 0x1000 0x20000
		ath11k_patch_mac $(mtd_get_mac_binary 0:mfgdata 0x6) 0
		ath11k_set_macflag
		;;
	tcl,t30-pro)
		caldata_extract "0:art" 0x1000 0x20000
		label_mac=$(mtd_get_mac_text factory 0x0)
		[ -n "$label_mac" ] && ath11k_patch_mac "$(macaddr_add "$label_mac" 1)" 0
		ath11k_set_macflag
		;;
	tplink,archer-ax53-v2)
		caldata_extract "0:ART" 0x1000 0x20000
		label_mac=$(get_mac_binary "/tmp/tp_data/default-mac" 0)
		[ -n "$label_mac" ] && ath11k_patch_mac "$(macaddr_add "$label_mac" -1)" 0
		ath11k_set_macflag
		ath11k_remove_regdomain
		;;
	tplink,archer-ax55-v1|\
	tplink,archer-ax58-v2)
		caldata_extract "0:ART" 0x1000 0x20000
		label_mac=$(get_mac_binary "/tmp/tp_data/default-mac" 0)
		[ -n "$label_mac" ] && ath11k_patch_mac "$(macaddr_add "$label_mac" 2)" 0
		ath11k_set_macflag
		ath11k_remove_regdomain
		;;
	tplink,eap650-outdoor-v1)
		caldata_from_file "/tmp/factory_data/radio" 0 0x20000
		label_mac=$(get_mac_binary /tmp/factory_data/default-mac 0)
		ath11k_patch_mac $label_mac 0
		ath11k_set_macflag
		;;
	tplink,mx515v-v1)
		caldata_from_file "/tmp/tp_data/0x04380000" 0 0x20000
		label_mac=$(get_mac_binary /tmp/tp_data/0x0434F100 0)
		[ -n "$label_mac" ] && ath11k_patch_mac "$label_mac" 0
		ath11k_set_macflag
		ath11k_remove_regdomain
		;;
	tplink,re700x)
		caldata_extract "0:art" 0x1000 0x20000
		label_mac=$(get_mac_binary /tmp/factory_data/default-mac 0)
		ath11k_patch_mac $(macaddr_add $label_mac 1) 0
		ath11k_set_macflag
		;;
	wallys,dr5018s)
		caldata_extract "0:ART" 0x1000 0x20000
		ath11k_set_macflag
		;;
	xiaomi,mi-router-ax3000t-v2|\
	xiaomi,ax6000|\
	xiaomi,cr8806|\
	xiaomi,ra80|\
	xiaomi,redmi-ax3000-ubootmod|\
	xiaomi,redmi-ax5400)
		caldata_extract "0:art" 0x1000 0x20000
		;;
	tplink,ex511-v2)
		dd if=/dev/zero of=/lib/firmware/$FIRMWARE bs=4096 count=32 2>/dev/null
		;;
	yuncore,ax830|\
	yuncore,ax850)
		caldata_extract "0:ART" 0x1000 0x20000
		label_mac=$(mtd_get_mac_binary 0:ART 0)
		ath11k_patch_mac $(macaddr_add $label_mac 2) 0
		ath11k_remove_regdomain
		ath11k_set_macflag
		;;
	esac
	;;
"ath11k/QCN6122/hw1.0/cal-ahb-b00a040.wifi.bin")
	case "$board" in
	avm,fritzbox-4050)
		/usr/bin/fritz_cal_extract -i 44 -s 0x484000 -e 0x208 \
			-l 131072 -o /lib/firmware/$FIRMWARE \
			$(find_mtd_chardev "urlader")
		wlan_mac=$(cat /proc/device-tree/chosen/macwlan2)
		ath11k_patch_mac $wlan_mac 0
		ath11k_set_macflag
		;;
	cmcc,mr3000d-ci)
		caldata_extract "0:art" 0x26800 0x20000
		wlan_mac=$(mtd_get_mac_binary 0:art 18)
		ath11k_patch_mac $wlan_mac 0
		ath11k_remove_regdomain
		ath11k_set_macflag
		;;
	cmcc,rax3000q)
		# Raw extract only, see the IPQ5018 case above.
		caldata_extract "0:art" 0x26800 0x20000
		;;
	cucc,vs010)
		caldata_extract "0:art" 0x26800 0x20000
		wlan_mac=$(mtd_get_mac_binary "0:art" 0x12)
		ath11k_patch_mac $wlan_mac 0
		ath11k_set_macflag
		;;
	cudy,p5)
		caldata_extract "0:art" 0x26800 0x20000
		wlan_mac=$(get_mac_binary "$(find_mtd_chardev bdinfo)" 0xde00)
		ath11k_patch_mac "$(macaddr_add "$wlan_mac" 2)" 0
		ath11k_set_macflag
		;;
	elecom,wrc-x3000gs2|\
	elecom,wrc-x3000gst2|\
	iodata,wn-dax3000gr|\
	zyxel,scr50axe)
		caldata_extract "0:art" 0x26800 0x20000
		wlan_mac=$(mtd_get_mac_ascii 0:appsblenv wifi1)
		ath11k_patch_mac $wlan_mac 0
		ath11k_set_macflag
		;;
	glinet,gl-b3000)
		caldata_extract "0:art" 0x26800 0x20000
		ath11k_patch_mac $(macaddr_add $(get_mac_label_dt) 4) 0
		ath11k_set_macflag
		;;
	h3c,magic-nx30|\
	h3c,magic-rc3000-v1|\
	h3c,magic-rc3000-v2|\
	h3c,magic-rc3000-v3)
		caldata_extract "0:art" 0x26800 0x20000
		ath11k_patch_mac $(macaddr_add $(mtd_get_mac_ascii 0:appsblenv ethaddr) 3) 0
		ath11k_set_macflag
		;;
	hangxin,hw3000b1)
		caldata_extract "0:art" 0x26800 0x20000
		ath11k_patch_mac $(macaddr_add $(mtd_get_mac_ascii 0:appsblenv ethaddr) 3) 0
		ath11k_set_macflag
		;;
	lingyan,lyw-30m)
		caldata_extract "0:art" 0x26800 0x20000
		wlan_mac=$(mtd_get_mac_binary "0:art" 0x12)
		ath11k_patch_mac $wlan_mac 0
		ath11k_set_macflag
		;;
	ruijie,rg-ma3063)
		caldata_extract "0:art" 0x26800 0x20000
		wlan_mac=$(macaddr_add $(mtd_get_mac_ascii 0:appsblenv eth1addr) 3)
		ath11k_patch_mac $wlan_mac 0
		ath11k_remove_regdomain
		ath11k_set_macflag
		;;
	ruijie,rg-ma3063-v3)
		# AP-MP03.5-C1 (V3): calibration at 0x26800, 5 GHz MAC from
		# ART 0x0 + 2, as in the dnovx DTS (macaddr_art_eth with
		# mac-address-increment 2). dnovx does not remove the regdomain,
		# and neither do we. Not confirmed on our unit.
		caldata_extract "0:art" 0x26800 0x20000
		wlan_mac=$(macaddr_add $(mtd_get_mac_binary "0:art" 0x0) 2)
		ath11k_patch_mac $wlan_mac 0
		ath11k_set_macflag
		;;
	linksys,mr2000|\
	linksys,mx2000)
		caldata_extract "0:art" 0x26800 0x20000
		label_mac=$(mtd_get_mac_ascii devinfo hw_mac_addr)
		ath11k_patch_mac $(macaddr_add $label_mac 2) 0
		ath11k_remove_regdomain
		ath11k_set_macflag
		;;
	linksys,mx6200)
		caldata_extract "0:art" 0x26800 0x20000
		label_mac=$(mtd_get_mac_ascii devinfo hw_mac_addr)
		ath11k_patch_mac $(macaddr_add $label_mac 3) 0
		ath11k_remove_regdomain
		ath11k_set_macflag
		;;
	mercusys,mr80x-v2)
		caldata_extract "0:art" 0x26800 0x20000
		label_mac=$(get_mac_binary "/tmp/tp_data/default-mac" 0)
		[ -n "$label_mac" ] && ath11k_patch_mac "$(macaddr_add "$label_mac" -2)" 0
		ath11k_set_macflag
		;;
	netgear,wax630e)
		caldata_extract "0:art" 0x26800 0x20000
		ath11k_patch_mac $(macaddr_add $(mtd_get_mac_binary 0:mfgdata 0x6) 64) 0
		ath11k_set_macflag
		;;
	tcl,t30-pro)
		caldata_extract "0:art" 0x4c000 0x20000
		label_mac=$(mtd_get_mac_text factory 0x0)
		[ -n "$label_mac" ] && ath11k_patch_mac "$(macaddr_add "$label_mac" 2)" 0
		ath11k_set_macflag
		;;
	tplink,archer-ax53-v2)
		caldata_extract "0:ART" 0x26800 0x20000
		label_mac=$(get_mac_binary "/tmp/tp_data/default-mac" 0)
		[ -n "$label_mac" ] && ath11k_patch_mac "$(macaddr_add "$label_mac" -2)" 0
		ath11k_set_macflag
		ath11k_remove_regdomain
		;;
	tplink,archer-ax55-v1|\
	tplink,archer-ax58-v2)
		caldata_extract "0:ART" 0x26800 0x20000
		label_mac=$(get_mac_binary "/tmp/tp_data/default-mac" 0)
		[ -n "$label_mac" ] && ath11k_patch_mac "$(macaddr_add "$label_mac" 3)" 0
		ath11k_set_macflag
		ath11k_remove_regdomain
		;;
	tplink,re700x)
		caldata_extract "0:art" 0x26800 0x20000
		label_mac=$(get_mac_binary /tmp/factory_data/default-mac 0)
		ath11k_patch_mac $(macaddr_add $label_mac 2) 0
		ath11k_set_macflag
		;;
	tplink,ex511-v2)
		dd if=/dev/zero of=/lib/firmware/$FIRMWARE bs=4096 count=32 2>/dev/null
		;;
	tplink,mx515v-v1)
		caldata_from_file "/tmp/tp_data/0x043A0000" 0 0x20000
		label_mac=$(get_mac_binary /tmp/tp_data/0x0434F100 0)
		[ -n "$label_mac" ] && ath11k_patch_mac "$(macaddr_add "$label_mac" 2)" 0
		ath11k_set_macflag
		ath11k_remove_regdomain
		;;
	wallys,dr5018s)
		caldata_extract "0:ART" 0x26800 0x20000
		ath11k_set_macflag
		;;
	xiaomi,mi-router-ax3000t-v2)
		caldata_extract "0:art" 0x26800 0x20000
		;;
	xiaomi,cr8806|\
	xiaomi,ra80|\
	xiaomi,redmi-ax3000-ubootmod)
		caldata_extract "0:art" 0x26800 0x20000
		;;
	yuncore,ax830)
		caldata_extract "0:ART" 0x4c000 0x20000
		label_mac=$(mtd_get_mac_binary 0:ART 0)
		ath11k_patch_mac $(macaddr_add $label_mac 3) 0
		ath11k_remove_regdomain
		ath11k_set_macflag
		;;
	esac
	;;
"ath11k/QCN6122/hw1.0/cal-ahb-b00b040.wifi.bin")
	case "$board" in
	glinet,gl-x2000)
		caldata_extract "0:art" 0x26800 0x20000
		ath11k_patch_mac $(macaddr_add $(mtd_get_mac_binary "0:art" 0x6) 3) 0
		ath11k_set_macflag
		;;
	linksys,mx6200)
		caldata_extract "0:art" 0x4c000 0x20000
		label_mac=$(mtd_get_mac_ascii devinfo hw_mac_addr)
		ath11k_patch_mac $(macaddr_add $label_mac 4) 0
		ath11k_remove_regdomain
		;;
	wallys,dr5018s)
		caldata_extract "0:ART" 0x4c000 0x20000
		ath11k_set_macflag
		;;
	zyxel,scr50axe)
		caldata_extract "0:art" 0x4C000 0x20000
		wlan_mac=$(mtd_get_mac_ascii 0:appsblenv wifi2)
		ath11k_patch_mac $wlan_mac 0
		ath11k_set_macflag
		;;
	esac
	;;
"ath11k/QCN9074/hw1.0/cal-pci-0000:01:00.0.bin")
	case "$board" in
	h3c,magic-bx54-eu|\
	h3c,magic-nx54)
		caldata_extract "0:art" 0x26800 0x20000
		ath11k_patch_mac $(macaddr_add $(mtd_get_mac_ascii 0:appsblenv ethaddr) 3) 0
		ath11k_set_macflag
		;;
	linksys,mr5500|\
	linksys,mx5500|\
	linksys,spnmx56)
		caldata_extract "0:art" 0x26800 0x20000
		label_mac=$(mtd_get_mac_ascii devinfo hw_mac_addr)
		ath11k_patch_mac $(macaddr_add $label_mac 2) 0
		ath11k_remove_regdomain
		ath11k_set_macflag
		;;
	netgear,wax630e)
		caldata_extract "0:art" 0x4c000 0x20000
		ath11k_patch_mac $(macaddr_add $(mtd_get_mac_binary 0:mfgdata 0x6) 32) 0
		ath11k_set_macflag
		;;
	tplink,eap650-outdoor-v1)
		caldata_from_file "/tmp/factory_data/radio1" 0 0x20000
		label_mac=$(get_mac_binary /tmp/factory_data/default-mac 0)
		ath11k_patch_mac $(macaddr_add $label_mac 1) 0
		ath11k_set_macflag
		;;
	xiaomi,ax6000|\
	xiaomi,redmi-ax5400)
		caldata_extract "0:art" 0x26800 0x20000
		;;
	yuncore,ax850)
		caldata_extract "0:ART" 0x26800 0x20000
		label_mac=$(mtd_get_mac_binary 0:ART 0)
		ath11k_patch_mac $(macaddr_add $label_mac 3) 0
		ath11k_remove_regdomain
		ath11k_set_macflag
		;;
	esac
	;;
*)
	exit 1
	;;
esac

# Flush it now: ath11k fails to start the radio on an empty cal file, so
# keep the window in which a power cut can leave one short.
sync
