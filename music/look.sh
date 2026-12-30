mkdir -p film
adb install -r -g music/app/build/outputs/apk/debug/*.apk
adb install -r music/app/build/outputs/apk/androidTest/debug/*.apk
adb shell wm size 720x1600; adb shell wm density 280
adb shell settings put global animator_duration_scale 1
adb logcat -c
# the version before, on this very phone, for an honest comparison
if [ -f old/old.apk ]; then
  adb install -r -g old/old.apk && adb install -r old/old-test.apk
  adb logcat -c; timeout 200 adb shell am instrument -w -e class com.dn0ne.player.ScrollTest app.years.music.test/androidx.test.runner.AndroidJUnitRunner; adb logcat -d -v time -s FILM:I | grep "list," > film/before.txt
  adb uninstall app.years.music.test; adb uninstall app.years.music
  adb install -r -g music/app/build/outputs/apk/debug/*.apk; adb install -r music/app/build/outputs/apk/androidTest/debug/*.apk; adb logcat -c
fi
(adb logcat -v time -s FILM:I Pearl:W AndroidRuntime:E TestRunner:E ActivityManager:W ActivityManager:E DEBUG:F libc:F > film/log.txt 2>&1) &
timeout 300 adb shell am instrument -w -e class com.dn0ne.player.RestTest app.years.music.test/androidx.test.runner.AndroidJUnitRunner > film/rest.txt 2>&1
timeout 300 adb shell am instrument -w -e class com.dn0ne.player.ScrollTest app.years.music.test/androidx.test.runner.AndroidJUnitRunner > film/scroll.txt 2>&1
timeout 720 adb shell am instrument -w -e many yes -e class com.dn0ne.player.LightFilm app.years.music.test/androidx.test.runner.AndroidJUnitRunner > film/result.txt 2>&1
echo "ended $?" >> film/result.txt
timeout 20 adb devices >> film/result.txt; pgrep -af qemu | cut -c1-80 >> film/result.txt
timeout 60 adb pull /sdcard/Android/data/app.years.music/files/film film/shots || true
pkill -f "logcat -v time" || true
grep -q "^OK" film/rest.txt && grep -q "^OK" film/scroll.txt && grep -q "^OK" film/result.txt
