import numpy as np,json,subprocess
SR=48000;tl=json.load(open('tl.json'));D=tl['dur'];N=int(D*SR);L={l['id']:l for l in tl['lines']}
wt=lambda i,s,n=0:[w[1] for w in L[i]['w'] if s in w[0].lower()][n]
v=np.fromfile('voice.f32',np.float32).astype(float);v=np.pad(v,(0,max(0,N-len(v))))[:N];T=np.arange(N)/SR
rg=np.random.default_rng(3);M=np.zeros((2,N));K=np.zeros((2,N));F=np.zeros((2,N));hz=lambda m:440*2**((m-69)/12)
def filt(x,a,b):
    X=np.fft.rfft(x);f=np.fft.rfftfreq(len(x),1/SR);return np.fft.irfft(X*(1/(1+(a/np.maximum(f,1))**4))/(1+(f/b)**4),len(x))
def add(B,s,t,g=1,pan=0):
    i=int(t*SR)
    if i<0:s=s[-i:];i=0
    s=s[:N-i]
    if i<N and len(s):B[0,i:i+len(s)]+=s*g*np.cos((pan+1)*np.pi/4)*1.41;B[1,i:i+len(s)]+=s*g*np.sin((pan+1)*np.pi/4)*1.41
turn=L['10']['s'];X=3.0;ST=5.2 # long equal-power overlaps: the bed never dips
dark=[[33,45,52,59,60],[29,41,48,57,64],[36,43,52,55,64],[31,43,50,57,59]]
light=[[29,41,48,57,64],[36,43,52,59,64],[31,43,50,59,62],[33,45,52,60,67]]
def pad(notes,d,fc):
    n=int((d+X)*SR);t=np.arange(n)/SR;o=np.zeros((2,n))
    for q,m in enumerate(notes):
        for c in(0,1):
            for dt in(-.04,.04):
                ph=rg.random()*6.28;f=hz(m+dt+(c-.5)*.03)
                for h in range(1,6):o[c]+=np.sin(2*np.pi*f*h*t+ph*h)/h**1.9*(1+.12*np.sin(2*np.pi*(.07+.02*q)*t+ph))
    e=np.sin(np.pi/2*np.clip(t/X,0,1))*np.sin(np.pi/2*np.clip((d+X-t)/X,0,1));return np.stack([filt(x,40,fc) for x in o])*e/len(notes)
def piano(m,g):
    t=np.arange(int(4*SR))/SR;f=hz(m);s=sum(np.sin(2*np.pi*f*h*(1+.0003*h*h)*t)*np.exp(-t*(.9+h*.7))/h**1.9 for h in range(1,6));return s*np.clip(t/.012,0,1)*np.clip((4-t)/.5,0,1)*g
t=-X;i=0;sw=None
while t<D:
    li=t+X/2>=turn-1
    if li and sw is None:sw=i
    c=(light[(i-sw)%4] if li else dark[i%4]);p=pad(c,ST,1000 if li else 620);k=int(t*SR);a=max(0,-k);q=min(p.shape[1],N-k);M[:,max(k,0):k+q]+=p[:,a:q]
    base=[c[4]+12 if c[4]<62 else c[4],c[3]+12,c[2]+12,c[3]+12]
    step=ST/4
    for z in range(4):
        if z%2==0 or li: add(K,piano(base[z],1 if z==0 else .65),t+X/2+z*step+rg.uniform(0,.03),1,(-.3,.2,.35,-.15)[z])
    t+=ST;i+=1
def swish(d=1.5): # soft breath of air
    n=int(d*SR);x=np.linspace(0,1,n);return filt(rg.normal(size=n),180,1100)*np.sin(np.pi*x)**2
def low(): # soft rounded swell
    t=np.arange(int(2.6*SR))/SR;return np.sin(2*np.pi*52*t)*np.sin(np.pi/2*np.clip(t/.45,0,1))**2*np.exp(-t*1.3)*np.clip((2.6-t)/.4,0,1)
def bell(m):
    t=np.arange(int(3*SR))/SR;return sum(a*np.sin(2*np.pi*hz(m)*r*t)*np.exp(-t*(1.6+r)) for r,a in((1,1),(2,.25),(3,.08)))*np.clip(t/.015,0,1)
for l in('03','04','05','07','08','10','12','13','15'):add(F,swish(),L[l]['s']-.85,.12)
for x in(wt('01','onze'),wt('04','onze'),wt('11','trois')+.9,wt('16','choisis')):add(F,low(),x-.2,.07)
for x,m in((wt('10','seule')-.3,76),(wt('12','sport')-.15,72),(wt('12','langue')-.2,76),(wt('12','projet')-.2,79),(wt('16','choisis'),84)):add(F,bell(m),x,.045)
def verb(x,d,dec):
    n=int(d*SR);ir=filt(rg.normal(size=n)*np.exp(-np.arange(n)/SR*dec)*np.clip(np.arange(n)/SR/.02,0,1),180,3500);ir/=np.sqrt((ir**2).sum());z=len(x)+n;return np.fft.irfft(np.fft.rfft(x,z)*np.fft.rfft(ir,z),z)[:len(x)]
K=np.stack([k*.7+verb(k,3.2,1.8)*.6 for k in K]);F=np.stack([f*.8+verb(f,2.5,2.2)*.4 for f in F])
rms=lambda x:np.sqrt((x**2).mean())
def level(x,w): # even out slow beating
    n=int(w*SR);p=np.pad((x**2).mean(0),n,mode='reflect');c=np.cumsum(p);e=np.sqrt((c[2*n:]-c[:-2*n])[:N]/(2*n)+1e-12);return x/np.maximum(e,.2*np.median(e))
M=level(M,.35)
M*=.030/rms(M);K*=.016/rms(K)
e=L['06']['e'];b=L['07']['s'];dip=1-.55*np.clip(np.minimum((T-e+.6)/1.2,(b+.8-T)/1.2),0,1)
# final fade follows the last word, black at the end
fin=np.clip((D-.05-T)/2.0,0,1)**1.3;ini=np.clip(T/.4,0,1)
bed=((M+K)*dip+F)*fin*ini
vv=np.stack([v+.035*verb(v,1.2,5) for _ in(0,1)])
np.save('bed.npy',bed.astype(np.float32));mix=vv+bed
(mix.T.astype(np.float32)).tofile('mix.f32')
import re
r=subprocess.run('ffmpeg -hide_banner -f f32le -ar 48000 -ac 2 -i mix.f32 -af ebur128 -f null -',shell=True,capture_output=True,text=True).stderr
I=float(re.findall(r'I:\s+(-?[\d.]+)',r)[-1]);g=-14.5-I
subprocess.run(f'ffmpeg -v error -y -f f32le -ar 48000 -ac 2 -i mix.f32 -af volume={g}dB,aresample=192000,alimiter=limit=.8:attack=5:release=120:level=0,aresample=48000 mix.wav',shell=True,check=True)
act=np.abs(v)>.02;db=lambda x:20*np.log10(rms(x));print('gain',round(g,1),'voix',db(v[act]),'fond',db(bed[:,act]))
# smoothness of the bed: largest jump between consecutive 100 ms windows
h=4800;w=np.array([db(bed[:,i:i+h]) for i in range(h*10,N-SR*3,h)]);i=np.argmax(np.abs(np.diff(w)));print('à',i*.1+1,'s');print('fond min/max',w.min(),w.max(),'saut max 100ms',np.abs(np.diff(w)).max())
