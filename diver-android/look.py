# Uses the app the way a person does, on a real Android with the real YouTube, and films it.
import subprocess,time,re,sys,os
P='com.yrs.diver.look'; M=P+'/com.yrs.diver.Main'; V='https://youtu.be/dQw4w9WgXcQ?si=abcdEFGH'; O='shots'; os.makedirs(O,exist_ok=True); bad=0
def sh(*a,t=120):
    try: return subprocess.run(['adb',*a],capture_output=True,timeout=t).stdout.decode(errors='replace')
    except subprocess.TimeoutExpired: return ''
def say(*a): print(*a,flush=True)
def ok(b,s):
    global bad; bad+=not b; say('ok     ' if b else 'WRONG  ',s)
def shot(n): open(f'{O}/{n}.png','wb').write(subprocess.run(['adb','exec-out','screencap','-p'],capture_output=True).stdout)
def do(d,*x): sh('shell','am','start','-n',M,'--es','do',d,*x)
def dump():
    for _ in range(4):
        sh('shell','uiautomator','dump','/sdcard/d.xml'); s=sh('shell','cat','/sdcard/d.xml')
        if '<node' in s: return s
        time.sleep(.5)
    return ''
def find(s,what):
    for m in re.finditer(r'<node [^>]*>',s):
        n=m[0]; d=re.search(r'content-desc="([^"]*)"',n)[1]; x=re.search(r' text="([^"]*)"',n)[1]
        if re.search(what,d) or re.search(what,x): b=list(map(int,re.findall(r'\d+',re.search(r'bounds="([^"]*)"',n)[1]))); return (b[0]+b[2])//2,(b[1]+b[3])//2,d or x
def see(what,s=15):
    'waits until it is there: the test machines are slow'
    t=time.time()
    while True:
        f=find(dump(),what)
        if f or time.time()-t>s: return f
        time.sleep(.3)
def tap(what,long=False):
    f=see(what)
    if not f: say('   not found:',what); return False
    x,y,_=f; sh('shell','input','swipe',str(x),str(y),str(x),str(y),'700') if long else sh('shell','input','tap',str(x),str(y)); return True
def log(tag='probe'): return sh('logcat','-d','-s',tag+':*','-v','raw')
def files(d): return [l for l in sh('shell','ls','-la',f'/sdcard/{d}/Diver').splitlines() if '.' in l.split()[-1] and '.pending' not in l and l.split()[-1] not in('.','..')]
def share(a,text): sh('shell',f"am start -a android.intent.action.SEND -t text/plain --es android.intent.extra.TEXT '{text}' -n {P}/com.yrs.diver.{a}")
def wait(f,s):
    t=time.time()
    while time.time()-t<s:
        r=f()
        if r: return time.time()-t
        time.sleep(.12)
sh('logcat','-G','8M'); sh('logcat','-c'); v=sh('shell','getprop','ro.build.version.release').strip(); say('Android',v,sh('shell','wm','size').strip())
S=[re.search(r'TotalTime: (\d+)',(sh('shell','am','force-stop',P),time.sleep(1),sh('shell','am','start','-W','-n',M))[2]) for _ in range(6)]; say('opens in',[int(m[1]) for m in S if m],'ms')

C=[re.search(r'TotalTime: (\d+)',(sh('shell','am','force-stop','com.android.settings'),time.sleep(1),sh('shell','am','start','-W','-a','android.settings.SETTINGS'))[2]) for _ in range(4)]; say('Android\'s own settings open in',[int(m[1]) for m in C if m],'ms')
for _ in range(4): sh('shell','am','force-stop',P); time.sleep(1); do('born'); time.sleep(3)
say('\n'.join(l for l in log().splitlines() if l.startswith('born')))
time.sleep(2); shot('1-empty')
see('Paste link',40); [tap('^(Wait|Close app)$') for _ in range(2) if find(dump(),'isn.t responding')]; do('clip','--es','text','hello'); wait(lambda:'clip set' in log(),15); time.sleep(5); f=see('Paste link'); sh('shell','input','tap',str(f[0]),str(f[1])); time.sleep(1); shot('2-not-a-link'); ok(bool(find(dump(),'isn.t a YouTube link')),'something else in the clipboard')
do('clip','--es','text',V); time.sleep(4); f=find(dump(),'Paste link'); sh('shell','input','tap',str(f[0]),str(f[1])); time.sleep(.12); shot('3-moment'); time.sleep(2.5); shot('4-sheet'); d=dump(); ok(bool(find(d,'^Sound')) and bool(find(d,'best')),'the sheet: '+', '.join(re.findall(r'content-desc="((?:Sound|\d+[pK])[^"]*)"',d)))
tap('^Sound'); time.sleep(.15); shot('5-sound'); w=wait(lambda:len(files('Music'))>0,20); ok(w is not None,f'pasted, Sound: {files("Music")}'); time.sleep(1); shot('6-here')
tap('Paste link'); time.sleep(2.5); tap('^1080p'); time.sleep(.6); shot('7-video'); w=wait(lambda:len(files('Movies'))>0,60); ok(w is not None,f'pasted, 1080p: {files("Movies")}'); time.sleep(1.5); shot('8-both')
tap('Never Gonna',long=True); time.sleep(.5); shot('9-delete'); x=dump(); f=find(x,'Never Gonna'); wd=int(re.search(r'(\d+)x',sh('shell','wm','size'))[1]); sh('shell','input','tap',str(int(wd*.86)),str(f[1])); time.sleep(1.5); shot('10-deleted'); ok(len(files('Movies'))==0,'deleted: '+str(files('Movies')))
do('none'); time.sleep(1.5); ok(not files('Music') and not files('Movies'),'all gone')
# shared, with the app closed
sh('shell','am','force-stop',P); sh('shell','am','start','-a','android.settings.SETTINGS'); time.sleep(3)
t=time.time(); share('Sound',V); time.sleep(.5); shot('11-share'); w=wait(lambda:len(files('Music'))>0,20); ok(w is not None,f'shared to Diver with the app closed: {time.time()-t:.1f} s with starting it, {files("Music")}'); shot('12-share-saved'); time.sleep(3); shot('13-share-away'); top=sh('shell','dumpsys','activity','activities'); ok('settings' in (re.search(r'(?:topResumedActivity|mResumedActivity)[^\n]*',top) or [''])[0].lower(),'and you are still in the other app')
share('Film','Look at this '+V); time.sleep(3.5); shot('14-share-video'); d=dump(); ok(bool(find(d,'best')) and not find(d,'^Sound'),'shared to Diver Video: '+', '.join(re.findall(r'content-desc="(\d+[pK][^"]*)"',d))); tap('^720p'); time.sleep(.8); shot('15-share-going'); w=wait(lambda:len(files('Movies'))>0,40); ok(w is not None,f'720p: {files("Movies")}'); time.sleep(4)
share('Sound','https://example.com/x'); time.sleep(1.5); shot('16-share-wrong'); sh('shell','input','keyevent','BACK'); time.sleep(1)
do('none'); time.sleep(1.5)
do('chooser'); time.sleep(5); shot('16b-chooser'); d=dump(); say('share menu:',[x for x in re.findall(r' text="([^"]*)"',d) if x]); f=find(d,'^Diver$')
if f: sh('shell','input','tap',str(f[0]),str(f[1])); time.sleep(2); shot('16c-chooser'); say('behind Diver:',[x for x in re.findall(r' text="([^"]*)"',dump()) if x])
for _ in range(3): sh('shell','input','keyevent','BACK'); time.sleep(.5)
sh('shell','am','start','-n',M); time.sleep(1)
# closed in the middle: it goes on; killed in the middle: it goes on from there
do('big'); time.sleep(3); sh('shell','input','keyevent','HOME'); time.sleep(.5); say('job:',re.findall(r'JOB #[^\n]*diver[^\n]*|user-initiated[^\n]*',sh('shell','dumpsys','jobscheduler',P))[:4]); r=sh('shell','am','stack','list'); i=re.search(r'taskId=(\d+): '+P,r); i and sh('shell','am','stack','remove',i[1]); time.sleep(2); say('swiped away; its process:',sh('shell','pidof',P).strip()); shot('17-home')
w=wait(lambda:len(files('Movies'))>0,150); ok(w is not None,f'the largest one, over one line, with the app swiped away: {files("Movies")}'); do('none'); time.sleep(2)
do('big'); time.sleep(4); do('state'); time.sleep(.5); sh('shell','am','force-stop',P); time.sleep(1); sh('shell','am','start','-n',M); time.sleep(1.5); do('state'); time.sleep(.3); shot('18-again'); w=wait(lambda:len(files('Movies'))>0,150); ok(w is not None,f'killed in the middle, it went on: {files("Movies")}'); do('state'); time.sleep(.5); say('\n'.join(l for l in log().splitlines() if l.startswith('list')))
sh('pull','/sdcard/Movies/Diver',f'{O}/killed',t=300); do('none'); time.sleep(2)
# without internet, and with it again
sh('shell','am','force-stop',P); sh('shell','svc','wifi','disable'); sh('shell','svc','data','disable'); time.sleep(3); sh('logcat','-c'); do('clip','--es','text',V); wait(lambda:'clip set' in log(),20); time.sleep(5); tap('Paste link'); time.sleep(4); shot('19-no-internet'); ok(bool(see('No internet')),'no internet, and it says so'); sh('shell','input','keyevent','BACK'); sh('shell','svc','wifi','enable'); sh('shell','svc','data','enable'); time.sleep(12)
# the engine, everything
sh('logcat','-c'); do('engine'); wait(lambda:'END ' in log(),900); l=log(); say(l); u=re.search(r'URL (\S+)',l); g=re.search(r'AGENT (.*)',l)
if u: [say('curl on the same phone:',sh('shell',f"curl -s -k -S -o /dev/null -r 0-{(n<<20)-1} -A '{g[1].strip()}' -w '%{{http_code}} %{{size_download}} %{{time_total}} %{{speed_download}}' '{u[1]}' 2>&1; echo; which curl")) for n in (4,10)]
bad+=l.count('WRONG')
sh('pull','/sdcard/Movies/Diver',f'{O}/films',t=600); do('none'); time.sleep(2); tap('Paste link'); time.sleep(2.5); tap('^Sound'); time.sleep(6); sh('pull','/sdcard/Music/Diver',f'{O}/songs')
sh('logcat','-c'); do('speed'); wait(lambda:'SPEED END' in log(),90); say(log()); bad+=('YouTube' not in log() and 'server' not in log()); do('songs'); time.sleep(1.5); shot('20-list'); do('songs','--ez','go','true'); time.sleep(1.5); shot('21-going')
# the very app people get
R='com.yrs.diver'; say(sh('install','-r','app/build/outputs/apk/release/app-release.apk').strip()); sh('shell','rm','-rf','/sdcard/Music/Diver'); say('its version',re.findall(r'versionName=\S+|targetSdk=\d+',sh('shell','dumpsys','package',R))[:2],'asks for',re.findall(r'android.permission.\w+',sh('shell','dumpsys','package',R).split('requested permissions')[-1].split('install permissions')[0]))
sh('shell','am','start','-n',R+'/com.yrs.diver.Main'); time.sleep(4); shot('22-release'); sh('shell','am','start','-a','android.settings.SETTINGS'); time.sleep(2); sh('shell',f"am start -a android.intent.action.SEND -t text/plain --es android.intent.extra.TEXT '{V}' -n {R}/com.yrs.diver.Sound"); w=wait(lambda:len(files('Music'))>0,25); ok(w is not None,f'the finished app, shared to: {files("Music")}'); time.sleep(3)
sh('shell',f"am start -a android.intent.action.SEND -t text/plain --es android.intent.extra.TEXT '{V}' -n {R}/com.yrs.diver.Film"); time.sleep(4); n=len(files('Movies')); tap('^360p'); w=wait(lambda:len(files('Movies'))>n,40); ok(w is not None,f'the finished app, a video: {files("Movies")[-1:]}'); shot('23-release-video')
sh('shell','input','keyevent','HOME'); sh('shell',"am start -a android.intent.action.SEND -t text/plain --es android.intent.extra.TEXT '%s'"%V); time.sleep(3); shot('24-share-list')
say('crashes:',sh('logcat','-d','-b','crash','-v','raw')[:3000] or 'none'); w=[l for l in log('diver').splitlines()]; say('notes:','\n'.join(w[:30]))
say('ALL RIGHT' if not bad else f'{bad} WRONG')
