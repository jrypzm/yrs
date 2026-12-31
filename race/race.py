import json,subprocess,time,re,statistics as st,sys,os,concurrent.futures as cf,urllib.request
V='dQw4w9WgXcQ'; MAC='Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36'
def curl(*a,body=None):
    r=subprocess.run(['curl','-sS','-4','--max-time','40',*a],input=body,capture_output=True); return r.stdout,r.stderr
def visitor():
    o,_=curl('-A',MAC,'https://www.youtube.com/sw.js_data'); t=o.decode(); return json.loads(t[t.index('['):])[0][2][0][0][13]
SAF='Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15'
F={
 'vision 1.02':dict(n='VISIONOS',i='101',v='1.02',ua=SAF,m=dict(osName='visionOS',osVersion='26.5.23O471',deviceMake='Apple',deviceModel='RealityDevice17,1')),
 'vision 1.04':dict(n='VISIONOS',i='101',v='1.04',ua='com.google.visionos.youtube/1.04(RealityDevice17,1; U; CPU visionOS 26_6_0 like Mac OS X; US)',m=dict(osName='visionOS',osVersion='26.6.0.23O770',deviceMake='Apple',deviceModel='RealityDevice17,1',platform='MOBILE')),
 'vision 0.1':dict(n='VISIONOS',i='101',v='0.1',ua='Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15',m=dict(osName='VISION_OS',osVersion='1.3',deviceMake='Apple',deviceModel='RealityDevice14,1',platform='MOBILE')),
 'producer':dict(n='IOS_PRODUCER',i='92',v='0.147.945',ua='com.google.ios.youtubeproducer/0.147.945 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)',m=dict(osName='iPhone',osVersion='18.3.2.22D82',deviceMake='Apple',deviceModel='iPhone16,2')),
}
def link(f,vis):
    c=dict(clientName=f['n'],clientVersion=f['v'],hl='en',gl='US',visitorData=vis,**f['m'])
    b=json.dumps(dict(context=dict(client=c),videoId=V,contentCheckOk=True,racyCheckOk=True)).encode(); t=time.time()
    o,e=curl('-X','POST','-H','Content-Type: application/json','-A',f['ua'],'-H','X-YouTube-Client-Name: '+f['i'],'-H','X-YouTube-Client-Version: '+f['v'],'-H','X-Goog-Visitor-Id: '+vis,'-H','Origin: https://www.youtube.com','--data-binary','@-','https://www.youtube.com/youtubei/v1/player?prettyPrint=false',body=b)
    try: j=json.loads(o)
    except Exception: return None,time.time()-t,(o[:80] or e[:120])
    a=[x for x in j.get('streamingData',{}).get('adaptiveFormats',[]) if x.get('url')]; s=j.get('playabilityStatus',{}).get('status')
    return a,time.time()-t,s
def best(a,mime): 
    x=[q for q in a if q['mimeType'].startswith(mime) and not q.get('isDrc')]; return max(x,key=lambda q:q.get('averageBitrate',0)) if x else None
def get(u,ua,lo,hi,extra=()):
    o,e=curl('-A',ua,'-r',f'{lo}-{hi}','-o','/dev/null','-w','%{http_code} %{size_download} %{time_total} %{time_starttransfer} %{http_version}',*extra,u); p=o.decode().split(); return (int(p[0]),int(p[1]),float(p[2]),float(p[3]),p[4]) if len(p)==5 else (0,0,0,0,e.decode()[:80])
import socket
from urllib.parse import urlparse,parse_qs
def fam(h):
    o=''
    for n,x in (('4',socket.AF_INET),('6',socket.AF_INET6)):
        try: socket.getaddrinfo(h,443,x); o+=n
        except Exception: pass
    return o or '-'
def others(u):
    'the same link on the other servers YouTube names in it'
    h=urlparse(u).hostname; q=parse_qs(urlparse(u).query); n=h.split('---')[0]; out=[]
    for m in q.get('mn',[''])[0].split(','):
        x=f'{n}---{m}.googlevideo.com'
        if m and x!=h: out.append((x,u.replace(h,x,1)))
    for f in q.get('fallback_host',[]): out.append((f,u.replace(h,f,1)))
    return out
host=lambda u:re.search('//([^/]+)',u)[1]
print('== doors: fresh visitor and link each time'); keep={}
for name,f in F.items():
    codes=[];lt=[];same=[];new=0;sts={};bad=[];good=[]
    for k in range(24):
        try: vis=visitor()
        except Exception as x: print('visitor',x); continue
        a,t,s=link(f,vis); sts[str(s)]=sts.get(str(s),0)+1; lt.append(t)
        if not a: codes.append('none'); continue
        q=best(a,'audio/mp4') or best(a,'video/mp4'); n=int(q['contentLength']); r=get(q['url'],f['ua'],0,min(n,4<<20)-1); codes.append(r[0])
        if r[0]==206: keep[name]=(a,f); good.append(host(q['url']))
        else:
            bad.append(host(q['url']))
            if len(bad)<=3: print('   refused:',r[0],host(q['url']),'has',fam(host(q['url'])),'others:',[(h,fam(h),get(v,f['ua'],0,min(n,4<<20)-1)[:3]) for h,v in others(q['url'])],{k:v for k,v in parse_qs(urlparse(q['url']).query).items() if k in('mn','ms','mm','mvi','initcwndbps','fallback_host','redirect_counter','rn')})
            for h,v in others(q['url']):
                if get(v,f['ua'],0,65535)[0]==206: keep.setdefault(name,([dict(z,url=z['url'].replace(host(z['url']),h,1)) for z in a],f)); break
            same.append([get(q['url'],f['ua'],0,65535)[0] for _ in range(3)])
        if k==0: print(name,'has',sorted((x['itag'],x.get('averageBitrate',0)//1000) for x in a if x['mimeType'].startswith('audio')),q['itag'],n)
        time.sleep(.4)
    print(f'{name}: codes',{c:codes.count(c) for c in set(codes)},'status',sts,'link median %.2f'%st.median(lt)); 
    if bad: print('   refused links asked again three times:',same[:8]); print('   refused hosts',{h:bad.count(h) for h in set(bad)},'good hosts',{h:good.count(h) for h in set(good)})
    sys.stdout.flush()
print('== one song: how to fetch it')
name=next((k for k in ('vision 1.04','vision 1.02','vision 0.1') if k in keep),None)
if name:
    a,f=keep[name]; ua=f['ua']
    for mime in ('audio/mp4','audio/webm'):
        q=best(a,mime)
        if not q: print(mime,'none'); continue
        n=int(q['contentLength']); print(mime,q['itag'],q.get('averageBitrate'),n)
        for lanes in (1,2,4,8):
            T=[]
            for _ in range(7):
                s=-(-n//lanes); t=time.time()
                with cf.ThreadPoolExecutor(lanes) as p: r=list(p.map(lambda i:get(q['url'],ua,i*s,min(n,(i+1)*s)-1),range(lanes)))
                T.append(time.time()-t)
                if any(x[0]!=206 for x in r): print('   odd',[x[0] for x in r])
            print('   %d lines: median %.3f, slowest %.3f'%(lanes,st.median(T),max(T)))
    big=[x for x in a if x['mimeType'].startswith('video') and int(x.get('contentLength',0))>40<<20]
    if big:
        q=min(big,key=lambda x:int(x['contentLength'])); n=int(q['contentLength']); print('large',n)
        for lanes in (1,3,6,10,16):
            t=time.time(); P=4<<20
            with cf.ThreadPoolExecutor(lanes) as p: r=list(p.map(lambda i:get(q['url'],ua,i*P,min(n,(i+1)*P)-1),range(-(-n//P))))
            print('   %d lines of 4 MB: %.2f s'%(lanes,time.time()-t),{x[0] for x in r})
    q=best(a,'audio/mp4'); n=int(q['contentLength'])
    if os.path.exists('./curl3'):
        for v in ('--http1.1','--http2','--http3-only'):
            R=[]
            for _ in range(9):
                r=subprocess.run(['./curl3','-sS','-4','--max-time','30',v,'-A',ua,'-r',f'0-{n-1}','-o','/dev/null','-w','%{http_code} %{time_total} %{time_appconnect} %{http_version}',q['url']],capture_output=True); R.append(r.stdout.decode().split() or [r.stderr.decode()[:90]])
            ok=[float(x[1]) for x in R if len(x)==4 and x[0]=='206']; print('  ',v,'median %.3f slowest %.3f'%(st.median(ok),max(ok)) if ok else R[0],R[0][-1])
print('== whole: Diver way against yt-dlp')
T=[]
for _ in range(8):
    vis=visitor(); t=time.time()
    for name in ('vision 1.02','vision 1.04','vision 0.1'):
        f=F[name]; a,_,s=link(f,vis); q=a and best(a,'audio/mp4')
        if not q: continue
        n=int(q['contentLength']); s=-(-n//4)
        with cf.ThreadPoolExecutor(4) as p: r=list(p.map(lambda i:get(q['url'],f['ua'],i*s,min(n,(i+1)*s)-1)[0],range(4)))
        if set(r)=={206}: break
    T.append(time.time()-t)
print('Diver way, one after another in a script: median %.2f slowest %.2f'%(st.median(T),max(T)))
for label,x in (('as YTDLnis does (cover, tags)',['--embed-thumbnail','--embed-metadata','-x']),('bare',[])):
    T=[];bad=0
    for i in range(6):
        t=time.time(); r=subprocess.run(['yt-dlp','-4','-q','--no-warnings','--force-overwrites','-f','140/bestaudio','-o',f'/tmp/y{i}.%(ext)s',*x,'https://www.youtube.com/watch?v='+V],capture_output=True); 
        if r.returncode: bad+=1; print('  ',r.stderr.decode()[-160:].strip())
        else: T.append(time.time()-t)
    print('yt-dlp',label,'median %.2f slowest %.2f'%(st.median(T),max(T)) if T else 'none','failed',bad)
