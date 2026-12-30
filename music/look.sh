mkdir -p film
adb install -r -g music/app/build/outputs/apk/debug/*.apk
adb install -r music/app/build/outputs/apk/androidTest/debug/*.apk
adb shell settings put global animator_duration_scale 1
adb logcat -G 8M; adb logcat -c
(adb shell am instrument -w -e class com.dn0ne.player.LightFilm app.years.music.test/androidx.test.runner.AndroidJUnitRunner > film/result.txt 2>&1) &
for i in $(seq 1 78); do sleep 10; grep -qE "^OK|FAILURES|crashed|INSTRUMENTATION" film/result.txt && break; if [ $i = 40 ] || [ $i = 41 ] || [ $i = 77 ]; then P=$(adb shell pidof app.years.music); echo "pid $P" >> film/where.txt; adb root >/dev/null 2>&1; sleep 2; adb shell "debuggerd -j $P" >> film/where.txt 2>&1; adb shell "top -b -n 1 -m 12" >> film/where.txt 2>&1; fi; done
adb logcat -d -s FILM:I Pearl:W AndroidRuntime:E TestRunner:E ActivityManager:W ActivityManager:E > film/log.txt
adb pull /sdcard/Android/data/app.years.music/files/film film/shots || true
cat film/log.txt | head -40; grep -q "^OK" film/result.txt
