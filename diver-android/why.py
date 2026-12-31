# Finds out which part of the app makes a download slow, on a real Android.
import subprocess,time
P='com.yrs.diver.look'
def sh(*a): return subprocess.run(['adb',*a],capture_output=True).stdout.decode(errors='replace')
time.sleep(30); sh('logcat','-G','8M'); sh('shell','am','start','-n',P+'/com.yrs.diver.Main'); time.sleep(8); sh('logcat','-c'); sh('shell','am','start','-n',P+'/com.yrs.diver.Main','--es','do','why')
t=time.time()
while time.time()-t<1500 and 'WHY END' not in sh('logcat','-d','-s','probe:*','-v','raw'): time.sleep(5)
print(sh('logcat','-d','-s','probe:*','-v','raw')); print(sh('shell','top','-b','-n','1','-m','12'))
# with the screen drawn only when it changes, and fewer lines
# and with the shelf and the screen apart
# with four pictures a second
