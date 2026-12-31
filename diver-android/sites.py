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

sh('logcat','-G','8M'); time.sleep(20); sh('shell','am','start','-n',M); time.sleep(6); sh('logcat','-c'); say('Android',sh('shell','getprop','ro.build.version.release').strip())
do('sites')
if not wait(lambda:'plain' in log(),25): say('  asked again'); do('sites')
wait(lambda:'SITES END' in log(),480); l=log(); say(l); bad+=l.count('WRONG')+('SITES END' not in l)
def paste(u):
    sh('logcat','-c'); do('clip','--es','text',u); wait(lambda:'clip set' in log(),15); time.sleep(3); f=see('Paste link')
    if not f: shot('0-no-button'); sh('shell','input','keyevent','BACK'); sh('shell','am','start','-n',M); time.sleep(3); f=see('Paste link')
    sh('shell','input','tap',str(f[0]),str(f[1]))
def pics(): return files('Pictures')
time.sleep(2); shot('1-empty'); paste('https://www.instagram.com/p/DhnSMFeEcyX/?igsh=x'); time.sleep(4); shot('2-album'); ok(bool(find(dump(),'^Save 17')),'the album, all chosen'); tap('^Picture 1,'); tap('^Video 3,'); time.sleep(.6); shot('3-two-out'); ok(bool(find(dump(),'^Save 15')),'two left out'); tap('^Save 15'); time.sleep(.7); shot('4-going'); ok(wait(lambda:len(pics())>=9,40) is not None,f'pictures here: {len(pics())}, videos {len(files("Movies"))}'); time.sleep(3); shot('5-here')
paste('https://www.instagram.com/p/DhnW19kDRMc/'); time.sleep(3.5); shot('6-one-picture'); d=dump(); ok(bool(find(d,'Instagram, picture')),'one picture, straight away')
paste('https://x.com/perrypumas/status/1065692031626829824'); time.sleep(3.5); shot('7-x-video'); d=dump(); ok(bool(find(d,'^Sound')) and bool(find(d,'^720p, best')),'a video of X: '+', '.join(re.findall(r'content-desc="((?:Sound|\d+p)[^"]*)"',d))); tap('^720p'); time.sleep(.6); shot('8-x-going'); time.sleep(5)
paste('https://www.reddit.com/r/Unexpected/comments/1cl9h0u/x/'); time.sleep(3.5); shot('9-reddit-video'); tap('^Sound'); time.sleep(4)
paste('https://www.instagram.com/reels/audio/564058920086577/'); time.sleep(5); shot('10-list'); ok(bool(find(dump(),'silly cat')),'a sound of Instagram')
paste('https://example.com/x'); time.sleep(1); shot('11-unknown'); paste('https://www.instagram.com/stories/nasa/1/'); time.sleep(2); shot('12-story'); sh('shell','input','keyevent','BACK')
n=len(pics()); sh('shell','am','start','-a','android.settings.SETTINGS'); time.sleep(3); share('Film','https://www.reddit.com/gallery/ib32hm'); time.sleep(4); shot('13-share-album'); tap('^Save 2'); time.sleep(1.2); shot('14-share-going'); time.sleep(4)
share('Sound','https://www.instagram.com/reels/audio/29204099802589017/?igsh=1'); time.sleep(1); shot('15-share-sound'); time.sleep(6); ok(any('Original audio' in x for x in files('Music')),'shared sound: '+str(files('Music')[-1:]))
share('Film','https://x.com/i/web/status/1629193457112686592'); time.sleep(2.2); shot('16-share-picture'); time.sleep(4); ok(len(pics())>=n+3,f'shared pictures: {len(pics())-n}')
sh('shell','am','start','-n',M); time.sleep(2); shot('17-list'); tap('A new face'); time.sleep(3); shot('18-opened'); say('opened by',re.search(r'(?:topResumedActivity|mResumedActivity)[^\n]*',sh('shell','dumpsys','activity','activities')) and re.search(r'(?:topResumedActivity|mResumedActivity)[^\n]*',sh('shell','dumpsys','activity','activities'))[0][:160])
say('crashes:',sh('logcat','-d','-b','crash','-v','raw')[:3000] or 'none'); say('notes:',log('diver')[:3000]); say('ALL RIGHT' if not bad else f'{bad} WRONG')
