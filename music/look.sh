mkdir -p film
adb install -r -g music/app/build/outputs/apk/debug/*.apk
adb install -r music/app/build/outputs/apk/androidTest/debug/*.apk
adb shell wm size 720x1600; adb shell wm density 280
adb shell settings put global animator_duration_scale 1
adb logcat -c
(adb logcat -v time -s FILM:I Pearl:W AndroidRuntime:E TestRunner:E ActivityManager:W ActivityManager:E DEBUG:F libc:F > film/log.txt 2>&1) &
timeout 300 adb shell am instrument -w -e class com.dn0ne.player.RestTest app.years.music.test/androidx.test.runner.AndroidJUnitRunner > film/rest.txt 2>&1
timeout 300 adb shell am instrument -w -e class com.dn0ne.player.ScrollTest app.years.music.test/androidx.test.runner.AndroidJUnitRunner > film/scroll.txt 2>&1
timeout 720 adb shell am instrument -w -e many yes -e class com.dn0ne.player.LightFilm app.years.music.test/androidx.test.runner.AndroidJUnitRunner > film/result.txt 2>&1
echo "ended $?" >> film/result.txt
timeout 20 adb devices >> film/result.txt; pgrep -af qemu | cut -c1-80 >> film/result.txt
timeout 60 adb pull /sdcard/Android/data/app.years.music/files/film film/shots || true
pkill -f "logcat -v time" || true
# the very program people get, squeezed and signed: it opens, lists the songs on the phone, plays one and opens the player
P=app.years.music
adb shell settings put global hide_error_dialogs 1; adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS; adb shell input keyevent BACK
adb uninstall $P.test; adb uninstall $P; adb install -r -g music/app/build/outputs/apk/release/*.apk; adb logcat -c
adb push music/app/src/androidTest/assets/tune.flac /sdcard/Music/Tune.flac; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Music/Tune.flac; sleep 4
snap() { adb exec-out screencap -p > film/release-$1.png; }
adb shell am start -W -n $P/com.dn0ne.player.MainActivity; sleep 9; snap 1
for i in 1 2 3 4 5 6; do adb shell uiautomator dump /sdcard/u.xml; adb shell cat /sdcard/u.xml > film/release-ui$i.xml; T=$(python3 - film/release-ui$i.xml <<'PY'
import re,sys
s=open(sys.argv[1]).read()
for w in ("Wait","Allow access to music","Start listening","Continue","Done","Next","Tune","Now playing"):
    m=re.search(r'(?:text|content-desc)="%s[^"]*"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"'%w,s)
    if m: a,b,c,d=map(int,m.groups()); print((a+c)//2,(b+d)//2); break
PY
); echo "tap $T"; [ -n "$T" ] && adb shell input tap $T; sleep 4; snap 2$i; done
adb shell pidof $P > film/release.txt || echo gone > film/release.txt; adb logcat -d -s AndroidRuntime:E >> film/release.txt
grep -q "^OK" film/rest.txt && grep -q "^OK" film/scroll.txt && grep -q "^OK" film/result.txt
