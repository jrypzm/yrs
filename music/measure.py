"""The old Pearl beside the new one on a real Android with 800 songs: how busy each is, and how much it writes, in four places.
Then the things that were broken, done by hand. python3 measure.py old.apk new.apk"""
import re,subprocess as S,sys,time,os
P='app.years.music'; os.makedirs('measure',exist_ok=True); bad=0
def sh(*a,t=90):
    try: return S.run(['adb',*a],capture_output=True,text=True,timeout=t,errors='replace').stdout
    except S.TimeoutExpired: return ''
def say(*a): print(*a,flush=True)
def ok(c,w):
    global bad; bad+=not c; say('ok    ' if c else 'WRONG ',w)
def dump():
    for _ in range(4):
        sh('shell','rm','-f','/sdcard/u.xml'); sh('shell','uiautomator','dump','/sdcard/u.xml',t=40); d=sh('shell','cat','/sdcard/u.xml')
        if '<node' in d: return d
        time.sleep(1)
    return ''
def find(what,d=None):
    for m in re.finditer(r'(?:text|content-desc)="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',d or dump()):
        if re.search(what,m[1]): a,b,c,e=map(int,m.groups()[1:]); return (a+c)//2,(b+e)//2
def tap(what,d=None):
    f=find(what,d)
    if f: sh('shell','input','tap',*map(str,f))
    return bool(f)
def shot(n): open(f'measure/{n}.png','wb').write(S.run(['adb','exec-out','screencap','-p'],capture_output=True,timeout=60).stdout)
def pid(): return sh('shell','pidof',P).strip().split(' ')[0]
def busy(p):
    s=sh('shell','cat',f'/proc/{p}/stat').rsplit(')',1)[-1].split(); io=sh('shell','cat',f'/proc/{p}/io')
    w=re.search(r'\nwrite_bytes: (\d+)',io); return (int(s[11])+int(s[12]))*10 if len(s)>12 else 0, int(w[1]) if w else 0
def threads(p):
    o=sh('shell',f'for t in /proc/{p}/task/*; do echo "$(cat $t/schedstat) $(grep ^voluntary $t/status | tr -dc 0-9) $(cat $t/comm)"; done'); r={}
    for l in o.splitlines():
        w=l.split(' ',4)
        if len(w)==5 and w[0].isdigit(): x=r.setdefault(w[4],[0,0]); x[0]+=int(w[0])/1e6; x[1]+=int(w[3] or 0)
    return r
def measure(sec=45):
    p=pid(); q=threads(p); a=busy(p); t=time.time(); time.sleep(sec); b=busy(p); d=time.time()-t; r=threads(p); d2=time.time()-t
    l=sorted(((v[0]-q.get(k,[0,0])[0])/d2,(v[1]-q.get(k,[0,0])[1])/d2,k) for k,v in r.items())[::-1][:7]; say('        '+', '.join(f'{k} {x:.1f} ms {y:.0f}x' for x,y,k in l if x>.2 or y>1))
    return (b[0]-a[0])/d,(b[1]-a[1])/d*60/1024
def state():
    up=float((sh('shell','cat','/proc/uptime') or '0').split()[0])*1000
    d=sh('shell','dumpsys','media_session'); i=d.find(f'package={P}'); m=re.search(r'state=PlaybackState \{state=([A-Z]*)\(?(\d+)\)?, position=(\d+), buffered position=-?\d+, speed=([\d.]+), updated=(\d+)',d[i:] if i>=0 else '')
    if not m: return ('none',0)
    on=(m[1] or m[2]) in ('PLAYING','3'); return m[1] or m[2],int(int(m[3])+((up-int(m[5]))*float(m[4]) if on else 0))
def plays(): return state()[0] in ('PLAYING','3')
W,H=720,1600
sh('root'); time.sleep(4); sh('wait-for-device'); sh('shell','wm','size',f'{W}x{H}'); sh('shell','wm','density','280'); sh('shell','settings','put','system','screen_off_timeout','1800000'); sh('shell','settings','put','global','hide_error_dialogs','1'); sh('shell','svc','power','stayon','true')
sh('push','songs/.','/sdcard/Music/',t=300); sh('shell','content','call','--method','scan_volume','--uri','content://media','--arg','external_primary',t=300); time.sleep(8)
say('songs on the phone:',sh('shell','content','query','--uri','content://media/external/audio/media','--projection','_id').count('Row'))
def install(apk):
    sh('uninstall',P); say(sh('install','-r','-g',apk,t=200).strip()[-20:]); sh('logcat','-c')
def welcome():
    for _ in range(7):
        d=dump()
        if find('^Song 0*1$|^Song 00',d): return d
        for w in ('^Wait$','^Allow access','^Done$'):
            if tap(w,d): break
        time.sleep(4)
    return dump()
out={}
for name,apk in (('old',sys.argv[1]),('new',sys.argv[2])):
    install(apk); r=sh('shell','am','start','-W','-n',f'{P}/com.dn0ne.player.MainActivity'); time.sleep(8); d=welcome(); shot(f'{name}-1-list')
    colds=[]
    for _ in range(6):
        sh('shell','am','force-stop',P); time.sleep(3); m=re.search(r'TotalTime: (\d+)',sh('shell','am','start','-W','-n',f'{P}/com.dn0ne.player.MainActivity')); colds.append(int(m[1]) if m else -1); time.sleep(5)
    time.sleep(6); ok(tap('^Song 0*3$'),f'{name}: a song is pressed'); time.sleep(14); ok(plays(),f'{name}: it plays {state()}')
    got=[('opens in',sorted(colds)[2],0)]
    got.append(('the list',*measure())); shot(f'{name}-2-playing')
    sh('shell','input','tap',str(W//3),str(H-90)); time.sleep(18); shot(f'{name}-3-player'); got.append(('the player, left alone',*measure()))
    sh('shell','input','keyevent','BACK'); time.sleep(2); sh('shell','input','keyevent','HOME'); time.sleep(8); got.append(('another app in front',*measure()))
    sh('shell','svc','power','stayon','false'); sh('shell','input','keyevent','SLEEP'); time.sleep(6); got.append(('in the pocket',*measure(70))); ok(plays(),f'{name}: still plays with the screen off {state()}')
    sh('shell','input','keyevent','WAKEUP'); sh('shell','wm','dismiss-keyguard'); sh('shell','svc','power','stayon','true'); time.sleep(2); out[name]=got
for a,b in zip(out['old'],out['new']):
    say(f'  {a[0]:26} {a[1]} ms -> {b[1]} ms' if a[0]=='opens in' else f'  {a[0]:26} busy {a[1]:.1f} -> {b[1]:.1f} ms a second,  writes {a[2]:.0f} -> {b[2]:.0f} KB a minute')

# ---- what was broken ----
sh('shell','am','start','-n',f'{P}/com.dn0ne.player.MainActivity'); time.sleep(4)
def view(uri): sh('shell','am','start','-a','android.intent.action.VIEW','-t','audio/ogg','-d',uri,'-n',f'{P}/com.dn0ne.player.MainActivity'); time.sleep(4)
def title():
    d=sh('shell','dumpsys','media_session'); i=d.find(f'package={P}'); m=re.search(r'description=([^\n]*)',d[i:]); return m[1] if m else ''
view('file:///sdcard/Music/song-0700.ogg'); ok('Song 0700' in title() and plays(),f'a file from another app plays: {title()} {state()}')
row=re.search(r'_id=(\d+)',sh('shell','content','query','--uri','content://media/external/audio/media','--projection','_id','--where',"\"title='Song 0650'\"")); view(f'content://media/external/audio/media/{row[1] if row else 0}'); ok('Song 0650' in title(),f'also by its number: {title()}')
sh('push','songs/song-0005.ogg','/sdcard/Download/Outside.ogg'); sh('shell','content','call','--method','scan_volume','--uri','content://media','--arg','external_primary'); time.sleep(3)
row=re.search(r'_id=(\d+)',sh('shell','content','query','--uri','content://media/external/audio/media','--projection','_id','--where',"\"_data like '%/Outside.ogg'\"")); view(f'content://media/external/audio/media/{row[1] if row else 0}'); ok('Song 0005' in title() and plays(),f'also from outside the music folder: {title()} {state()}'); shot('5-outside')
view('file:///sdcard/Music/song-0700.ogg'); time.sleep(9); a=state()
sh('shell','settings','put','system','font_scale','1.15'); time.sleep(5); b=state(); ok(b[1]>=a[1]-1500 and 'Song 0700' in title(),f'larger text does not start the song again: {a} {b}'); sh('shell','settings','put','system','font_scale','1.0'); time.sleep(5)
# moved from outside while it is paused
sh('shell','input','keyevent','MEDIA_PAUSE'); time.sleep(2); ok(not plays(),'paused')
# closed: the player goes too, also after the screen was made anew
sh('shell','input','keyevent','HOME'); time.sleep(1); sh('shell','input','keyevent','APP_SWITCH'); time.sleep(3); sh('shell','input','swipe','360','800','360','100','120'); time.sleep(6)
ok('PlaybackService' not in sh('shell','dumpsys','activity','services',P),'swept away while paused, nothing of it stays behind'); shot('6-swept')
sh('shell','am','start','-n',f'{P}/com.dn0ne.player.MainActivity'); time.sleep(7); d=dump(); ok('Song 0700' in d,'and the song is back when it is opened again'); shot('7-back')
# the battery saver, turned on and off while a song plays: it goes on, and the moment is right
view('file:///sdcard/Music/song-0700.ogg'); time.sleep(5)
def saver(): tap('^More$'); time.sleep(1.5); tap('^Battery saver'); time.sleep(4)
a=state(); t=time.time(); saver(); b=state(); d=(time.time()-t)*1000; ok(plays() and abs(b[1]-a[1]-d)<1500,f'battery saver on: {a} {b} after {d:.0f} ms'); say('       ',measure(30)); shot('9-saver')
a=state(); t=time.time(); saver(); b=state(); d=(time.time()-t)*1000; ok(plays() and abs(b[1]-a[1]-d)<1500,f'and off: {a} {b} after {d:.0f} ms')
sh('shell','input','keyevent','MEDIA_NEXT'); time.sleep(3); ok('Song 0701' in title(),f'the next one: {title()}')
# search by words in any order
tap('^Search$'); time.sleep(3); sh('shell','input','text','0042%sSong'); time.sleep(2); ok(bool(find('^Song 0042$')),'two words in the other order find it'); shot('8-search')
say('crashes:',sh('logcat','-d','-b','crash','-v','raw')[:2500] or 'none')
say('ALL RIGHT' if not bad else f'{bad} WRONG')
