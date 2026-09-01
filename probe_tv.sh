#!/bin/sh
# Probe the target TV. Trimmed to what the About-screen photo did NOT answer.
#
# SETTLED by the photo: Android 9 / API 28, 4 core, 8GB storage,
# firmware 20200826 (Aug 2020), whitelabel AOSP "SMART_TV".
# Flutter is supported (needs API >= 24). Renderer will be Skia (Impeller is API 29+).
#
# Enable Developer Options on the TV (tap Build/Firmware Version 7x), turn on
# USB or network debugging, then:
#   adb connect <tv-ip>:5555      (or plug in USB)
#   sh probe_tv.sh

echo "=== 1. RAM  — the top unknown. Spec now assumes 1GB; confirm or refute. ==="
adb shell cat /proc/meminfo | head -3
echo

echo "=== 2. WEBVIEW VERSION  — decides if YouTube + your player work at all ==="
adb shell dumpsys webviewupdate | grep -iE 'package|version|current' | head -20
echo "-- what could provide/replace it --"
adb shell pm list packages | grep -iE 'webview|chrome|browser'
echo "   Chromium >= 80 : fine.  ~60s : YouTube and modern embeds will break."
echo "   API 28 has the 'WebView implementation' dev option, so a bad one IS swappable."
echo

echo "=== 3. GPU  — how much animation headroom Skia has ==="
adb shell dumpsys SurfaceFlinger | grep -iE 'GLES|vendor|renderer' | head -5
echo

echo "=== 4. CPU ABI  — build target. armeabi-v7a only = drop arm64 from the build. ==="
adb shell getprop ro.product.cpu.abi
adb shell getprop ro.product.cpu.abilist
echo

echo "=== 5. LEANBACK?  — absent means ship the plain LAUNCHER category, not TV ==="
adb shell pm list features | grep -iE 'leanback|television|touchscreen'
echo

echo "=== 6. PLAY SERVICES  — absent means WebView can never self-update ==="
adb shell pm list packages | grep -iE 'gms|vending|gsf'
echo

echo "=== 7. REAL SOC  — Amlogic/Allwinner/Rockchip tells you the GPU class ==="
adb shell getprop | grep -iE 'rockchip|amlogic|allwinner|mstar|board.platform|hardware'
