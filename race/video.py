import sys,re,json,time,subprocess,concurrent.futures as cf
src=open('race/race.py').read(); exec(src[:src.index("print('== doors")])
print('== doors'); K={}
for name,f in F.items():
    a,t,s=link(f,visitor())
    if not a: print(name,s); continue
    K[name]=a; vs=[x for x in a if x['mimeType'].startswith('video')]
    print(name,s,'%.2f s'%t,len(vs),'videos')
    for x in sorted(vs,key=lambda x:(-x['height'],x['mimeType'])): print('  ',x['itag'],x['qualityLabel'],x['fps'],x['mimeType'].replace('"',''),x['averageBitrate']//1000 if 'averageBitrate' in x else x['bitrate']//1000,'kbps',int(x.get('contentLength',0))>>20,'MB',x.get('colorInfo',{}).get('transferCharacteristics',''))
def whole(u,ua,n,to,lanes=10,P=4<<20):
    def one(i):
        lo,hi=i*P,min(n,(i+1)*P)-1
        for k in range(4):
            r=subprocess.run(['curl','-sS','-4','--max-time','60','-A',ua,'-r',f'{lo}-{hi}','-w','%{stderr}%{http_code}',u],capture_output=True)
            if len(r.stdout)==hi-lo+1: return r.stdout
        raise Exception('piece %d %s'%(i,r.stderr[-60:]))
    t=time.time()
    with cf.ThreadPoolExecutor(lanes) as p, open(to,'wb') as o:
        for d in p.map(one,range(-(-n//P))): o.write(d)
    return time.time()-t
print('== whole videos, sound put in without re-encoding')
a=K.get('vision 1.02') or next(iter(K.values())); ua=F['vision 1.02']['ua']; m4=best(a,'audio/mp4'); op=best(a,'audio/webm')
whole(m4['url'],ua,int(m4['contentLength']),'/tmp/a.m4a'); op and whole(op['url'],ua,int(op['contentLength']),'/tmp/a.webm')
def pick(h,c): 
    x=[q for q in a if q.get('height')==h and c in q['mimeType']]; return max(x,key=lambda q:q['bitrate']) if x else None
hs=sorted({q['height'] for q in a if q.get('height')},reverse=True)
for h in hs[:4]:
    for c in ('av01','vp','avc1'):
        q=pick(h,c)
        if not q: continue
        n=int(q['contentLength'])
        try: t=whole(q['url'],ua,n,'/tmp/v')
        except Exception as e: print(h,c,'failed',e); continue
        T=time.time(); r=subprocess.run(['ffmpeg','-y','-v','error','-i','/tmp/v','-i','/tmp/a.m4a','-map','0:v','-map','1:a','-c','copy','/tmp/o.mp4'],capture_output=True); tm=time.time()-T
        p=subprocess.run(['ffprobe','-v','error','-show_entries','stream=codec_name,width,height,duration','-of','csv=p=0','/tmp/o.mp4'],capture_output=True).stdout.decode().split()
        d=subprocess.run(['ffmpeg','-v','error','-ss','60','-t','4','-i','/tmp/o.mp4','-f','null','-'],capture_output=True).stderr.decode()[:120]
        print(h,q['qualityLabel'],q['itag'],c,n>>20,'MB down %.2f s'%t,'mux %.2f s'%tm,r.stderr.decode()[:120],p,'decodes' if not d else d)
