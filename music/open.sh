# Films how the finished app opens: fresh, and on coming back. Run by music-look.yml in place of look.sh when only the opening changed.
mkdir -p film; P=app.years.music
adb install -r -g music/app/build/outputs/apk/release/*.apk
adb shell settings put global hide_error_dialogs 1; adb shell settings put global animator_duration_scale 1
adb push music/app/src/androidTest/assets/tune.flac /sdcard/Music/Tune.flac; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Music/Tune.flac
adb shell am start -W -n $P/com.dn0ne.player.MainActivity; sleep 12
for i in 1 2 3; do adb shell uiautomator dump /sdcard/u.xml; T=$(adb shell cat /sdcard/u.xml | python3 -c "
import re,sys
s=sys.stdin.read()
for w in ('Wait','Allow access to music','Start listening','Continue','Done','Next'):
    m=re.search('(?:text|content-desc)=\"%s[^\"]*\"[^>]*bounds=\"\[(\d+),(\d+)\]\[(\d+),(\d+)\]'%w,s)
    if m: a,b,c,d=map(int,m.groups()); print((a+c)//2,(b+d)//2); break"); echo "tap $T"; [ -n "$T" ] && adb shell input tap $T; sleep 4; done
adb exec-out screencap -p > film/list.png
for n in 1 2 3 4; do
  adb shell am force-stop $P; adb shell input keyevent HOME; sleep 4
  adb shell "screenrecord --bit-rate 20000000 --time-limit 8 /sdcard/open$n.mp4 & sleep 2; am start -n $P/com.dn0ne.player.MainActivity; wait"; adb pull /sdcard/open$n.mp4 film/
  adb shell dumpsys gfxinfo $P framestats > film/frames$n.txt
done
adb shell input keyevent HOME; sleep 4; adb shell dumpsys gfxinfo $P reset > /dev/null
adb shell "screenrecord --bit-rate 20000000 --time-limit 7 /sdcard/back.mp4 & sleep 2; am start -n $P/com.dn0ne.player.MainActivity; wait"; adb pull /sdcard/back.mp4 film/
adb shell dumpsys gfxinfo $P framestats > film/framesback.txt
adb shell pidof $P > film/release.txt; adb logcat -d -s AndroidRuntime:E >> film/release.txt
