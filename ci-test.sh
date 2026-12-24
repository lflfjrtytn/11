#!/bin/bash
# Ставит помощника и тестовую карточку на виртуальный телефон и делает снимки.
set -x
mkdir -p shots
adb shell settings put global hide_error_dialogs 1; sleep 45
adb shell am force-stop com.google.android.apps.nexuslauncher
adb install -r out/shop-helper.apk
adb install -r out/fake.apk
adb shell settings put secure enabled_accessibility_services kz.shophelper/kz.shophelper.Svc
adb shell settings put secure accessibility_enabled 1
sleep 5
adb logcat -c
adb shell am start -n kz.shophelper/.Main; sleep 4; adb exec-out screencap -p > shots/1-main.png
adb shell am start -n com.xunmeng.pinduoduo/kz.fakeshop.Card; sleep 3; adb exec-out screencap -p > shots/2-chip.png
sleep 6; adb exec-out screencap -p > shots/3-bubble.png
D=$(adb shell wm density | grep -o '[0-9]*' | tail -1); H=$(adb shell wm size | grep -o 'x[0-9]*' | tail -1 | tr -d x); W=$(adb shell wm size | grep -o '[0-9]*x' | tail -1 | tr -d x)
adb shell input tap $((W - 37*D/160)) $((493*D/160)); sleep 9; adb exec-out screencap -p > shots/4-panel.png
grep_log() { adb logcat -d -s ShopHelper chromium | tail -40; }; echo "=== LOG"; grep_log
adb shell input tap $((W/2)) $((H - 105*D/160)); sleep 3; adb exec-out screencap -p > shots/4b-order.png
adb shell input keyevent BACK; sleep 2; adb exec-out screencap -p > shots/5-closed.png
adb shell input tap $((W - 37*D/160)) $((493*D/160)); sleep 4
adb shell input tap $((W*788/1000)) $((H*497/1000)); sleep 3; adb exec-out screencap -p > shots/5a-settings.png
adb shell input tap $((W*75/100)) $((H*50/100)); sleep 3; adb shell input text 2.5; sleep 2; adb exec-out screencap -p > shots/5b-typing.png
adb shell input keyevent BACK; sleep 1; adb shell input keyevent BACK; sleep 2
adb shell input keyevent HOME; sleep 3; adb exec-out screencap -p > shots/6-home.png
adb logcat -d > shots/log.txt
echo "=== CRASHES"; grep -A25 "FATAL EXCEPTION" shots/log.txt; grep -iE "chromium.*(error|uncaught)|ShopHelper" shots/log.txt | head
! grep -q "FATAL EXCEPTION" shots/log.txt
