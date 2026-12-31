import json,subprocess,time,re,statistics as st
src=open('race/race.py').read(); exec(src[:src.index("print('== doors")])
from urllib.parse import urlparse,parse_qs
f=F['vision 1.02']; vis=visitor(); a,t,s=link(f,vis); q=best(a,'audio/mp4'); u=q['url']; n=int(q['contentLength']); Q=parse_qs(urlparse(u).query)
print('== doors',s,'host',host(u),fam(host(u)),{k:Q.get(k) for k in('mn','mvi','fvip','mm','ms','fallback_host','ip')and('mn','mvi','fvip','mm','ms','fallback_host')}, 'sparams',Q.get('sparams'),Q.get('lsparams'))
h0=host(u); mn=Q.get('mn',[''])[0].split(','); mvi=Q.get('mvi',['1'])[0]; fv=Q.get('fvip',['1'])[0]
print('main',get(u,f['ua'],0,n-1))
for m in mn:
    for k in {mvi,fv}:
        for extra in ('','&fallback_count=1','&cmo=pf=1'):
            h=f'rr{k}---{m}.googlevideo.com'; print('  ',h,fam(h),extra,get(u.replace(h0,h,1)+extra,f['ua'],0,n-1))
for h in ('redirector.googlevideo.com','manifest.googlevideo.com'): print('  ',h,fam(h),get(u.replace(h0,h,1),f['ua'],0,n-1), 'following',get(u.replace(h0,h,1),f['ua'],0,n-1,('-L',)))
c=dict(clientName=f['n'],clientVersion=f['v'],hl='en',gl='US',visitorData=vis,**f['m']); b=json.dumps(dict(context=dict(client=c),videoId=V,contentCheckOk=True,racyCheckOk=True)).encode()
mask='playabilityStatus(status,reason),videoDetails(videoId,title,author,lengthSeconds,isLive,isLiveContent,thumbnail),streamingData(expiresInSeconds,adaptiveFormats),adPlacements,adSlots'
def ask(url,*more):
    r=subprocess.run(['curl','-sS','-4','-X','POST','-H','Content-Type: application/json','-A',f['ua'],'-H','X-YouTube-Client-Name: 101','-H','X-YouTube-Client-Version: '+f['v'],'-H','X-Goog-Visitor-Id: '+vis,'-H','Origin: https://www.youtube.com','--data-binary','@-','-o','/tmp/o','-w','%{http_code} %{size_download} %{time_starttransfer} %{time_total} %{time_appconnect}',*more,url],input=b,capture_output=True); return r.stdout.decode().split()
P='https://www.youtube.com/youtubei/v1/player?prettyPrint=false'
import urllib.parse
for name,url,more in (('plain',P,()),('gzip',P,('-H','Accept-Encoding: gzip')),('br',P,('-H','Accept-Encoding: br')),('mask header',P,('-H','Accept-Encoding: gzip','-H','X-Goog-FieldMask: '+re.sub(r'\w+\([^)]*\)',lambda m:m[0],'playabilityStatus.status,playabilityStatus.reason,videoDetails,streamingData.adaptiveFormats,adPlacements,adSlots'))),('fields',P+'&fields='+urllib.parse.quote(mask),('-H','Accept-Encoding: gzip')),('googleapis',P.replace('www.youtube.com','youtubei.googleapis.com'),('-H','Accept-Encoding: gzip')),('googleapis mask',P.replace('www.youtube.com','youtubei.googleapis.com'),('-H','Accept-Encoding: gzip','-H','X-Goog-FieldMask: playabilityStatus.status,playabilityStatus.reason,videoDetails,streamingData.adaptiveFormats,adPlacements,adSlots'))):
    R=[ask(url,*more) for _ in range(9)]; ok=[r for r in R if r[0]=='200']
    print('%-16s'%name,{r[0] for r in R},'bytes',R[-1][1],'first %.3f all %.3f tls %.3f'%tuple(st.median(float(r[k]) for r in R) for k in (2,3,4)))
json_=json.loads(link and subprocess.run(['curl','-sS','-4','-X','POST','-H','Content-Type: application/json','-A',f['ua'],'-H','X-YouTube-Client-Name: 101','-H','X-YouTube-Client-Version: '+f['v'],'-H','X-Goog-Visitor-Id: '+vis,'-H','X-Goog-FieldMask: playabilityStatus.status,playabilityStatus.reason,videoDetails,streamingData.adaptiveFormats,adPlacements,adSlots','--data-binary','@-',P],input=b,capture_output=True).stdout)
print('with mask:',{k:(len(json.dumps(v))) for k,v in json_.items()}, 'formats',len(json_.get('streamingData',{}).get('adaptiveFormats',[])))
print(json.dumps([x for x in a if x['itag'] in(251,313,401)],indent=0)[:2600])
print({k:(v if len(str(v))<200 else '...') for k,v in json_.get('videoDetails',{}).items()})
subprocess.run(['curl','-sS','-4','-A',f['ua'],'-r','0-3000','-o','/tmp/w',[x for x in a if x['itag']==313][0]['url']]); print('vp9 head',open('/tmp/w','rb').read()[:900].hex())
subprocess.run(['curl','-sS','-4','-A',f['ua'],'-r','0-3000','-o','/tmp/w',[x for x in a if x['itag']==401][0]['url']]); print('av1 head',open('/tmp/w','rb').read()[:1100].hex())
