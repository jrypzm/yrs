mkdir -p film
adb install -r -g music/app/build/outputs/apk/debug/*.apk
adb install -r music/app/build/outputs/apk/androidTest/debug/*.apk
adb shell wm size 720x1600; adb shell wm density 280
adb shell settings put global animator_duration_scale 1
adb logcat -c
(while sleep 5; do ps -eo rss,vsz,nlwp,comm | grep qemu >> film/emulator.txt; done) &
(adb logcat -v time -s FILM:I Pearl:W AndroidRuntime:E TestRunner:E ActivityManager:W ActivityManager:E DEBUG:F libc:F > film/log.txt 2>&1) &
timeout 720 adb shell am instrument -w -e light $LIGHT -e class com.dn0ne.player.LightFilm app.years.music.test/androidx.test.runner.AndroidJUnitRunner > film/result.txt 2>&1
echo "ended $?" >> film/result.txt
timeout 20 adb devices >> film/result.txt; pgrep -af qemu | cut -c1-80 >> film/result.txt; free -m >> film/result.txt; sudo dmesg | grep -iE "segf|trap|oom|kill|emulator|qemu" | tail -5 >> film/result.txt; find /tmp/android-runner -name '*.dmp' -o -name '*.log' | head >> film/result.txt
timeout 60 adb pull /sdcard/Android/data/app.years.music/files/film film/shots || true
grep -q "^OK" film/result.txt
