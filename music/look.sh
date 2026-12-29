mkdir -p film
adb install -r -g music/app/build/outputs/apk/debug/*.apk
adb install -r music/app/build/outputs/apk/androidTest/debug/*.apk
adb shell settings put global animator_duration_scale 1
adb logcat -c
adb shell am instrument -w -e class com.dn0ne.player.LightFilm app.years.music.test/androidx.test.runner.AndroidJUnitRunner | tee film/result.txt
adb logcat -d -s FILM:I Pearl:W AndroidRuntime:E TestRunner:E > film/log.txt
adb pull /sdcard/Android/data/app.years.music/files/film film/shots || true
cat film/log.txt; grep -q "^OK" film/result.txt
