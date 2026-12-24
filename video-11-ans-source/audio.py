import numpy as np,json,subprocess
SR=48000;tl=json.load(open('tl.json'));D=tl['dur'];N=int(D*SR);L={l['id']:l for l in tl['lines']}
wt=lambda i,s,n=0:[w[1] for w in L[i]['w'] if s in w[0].lower()][n]
v=np.fromfile('voice.f32',np.float32);v=np.pad(v,(0,max(0,N-len(v))))[:N]
rg=np.random.default_rng(3);M=np.zeros((2,N));F=np.zeros((2,N))
def lp(x,fc): # fft lowpass
    X=np.fft.rfft(x);f=np.fft.rfftfreq(len(x),1/SR);return np.fft.irfft(X/(1+(f/fc)**4),len(x))
def bp(x,a,b):
    X=np.fft.rfft(x);f=np.fft.rfftfreq(len(x),1/SR);return np.fft.irfft(X*(f>a)/(1+(f/b)**4),len(x))
def add(B,s,t,g=1,pan=0):
    i=int(t*SR)
    if i<0: s=s[-i:];i=0
    s=s[:N-i]
    if len(s)<1:return
    B[0,i:i+len(s)]+=s*g*(1-max(0,pan));B[1,i:i+len(s)]+=s*g*(1+min(0,pan))
hz=lambda m:440*2**((m-69)/12)
def pad(notes,d,fc):
    n=int((d+1.6)*SR);t=np.arange(n)/SR;o=np.zeros((2,n))
    for m in notes:
        for c in(0,1):
            for dt in(-.06,.05):
                ph=rg.random()*6.28;f=hz(m+dt+(c-.5)*.05)
                for h in range(1,9):o[c]+=np.sin(2*np.pi*f*h*t+ph*h)/h**1.4
    e=np.minimum(1,t/1.3)*np.minimum(1,(d+1.6-t)/1.6)
    return np.stack([lp(x,fc) for x in o])*e/len(notes)
turn=L['10']['s']-.3;hope=L['11']['s'];end=L['16']['e']
dark=[[33,45,52,57,60],[29,41,48,53,57],[26,38,50,53,57],[28,40,52,55,59]]
light=[[29,41,53,57,60,64],[36,48,55,60,64],[31,43,55,59,62],[33,45,57,60,64]]
def seq(ch,a,b,step,fc,g):
    t=a;i=0
    while t<b-.2:
        d=min(step,b-t);p=pad(ch[i%len(ch)],d,fc);k=int(t*SR);q=min(p.shape[1],N-k);M[:,k:k+q]+=p[:,:q]*g;t+=step;i+=1
seq(dark,0,turn,4.0,620,.16);seq(light,turn,D-.2,3.4,1500,.15)
# piano-like plucks
def pluck(m,d=2.2):
    t=np.arange(int(d*SR))/SR;f=hz(m);return sum(np.sin(2*np.pi*f*h*t)*np.exp(-t*(1.6+h*1.1))/h**1.5 for h in range(1,7))*np.minimum(1,t/.004)
for i,t in enumerate(np.arange(0,turn,1.0)): add(M,pluck([69,72,76,72][i%4] if i//4%2==0 else [65,69,72,69][i%4]),t,.045,(-.3,.3)[i%2])
i=0
for t in np.arange(turn+.2,end+.6,.425):
    c=light[int((t-turn)/3.4)%4];add(M,pluck(c[-3:][i%3]+12,1.6),t,.055,(-.35,.35)[i%2]);i+=1
def kick(f=48,d=.5):
    t=np.arange(int(d*SR))/SR;return np.sin(2*np.pi*(f*t+70*(1-np.exp(-t*30))/30))*np.exp(-t*7)
def impact():
    t=np.arange(int(2.2*SR))/SR;return np.sin(2*np.pi*(36*t+60*(1-np.exp(-t*18))/18))*np.exp(-t*2.6)+lp(rg.normal(size=len(t)),900)*np.exp(-t*9)*1.2
for t in np.arange(0,turn-.4,2.0): add(M,kick(),t,.28);add(M,kick(),t+.28,.17)   # heartbeat
for t in np.arange(hope,end,.85): add(M,kick(52,.4),t,.27)
def whoosh(d=.75):
    n=int(d*SR);t=np.linspace(0,1,n);return bp(rg.normal(size=n),250,2600)*np.sin(np.pi*t)**3
def tick(f=2400,d=.03):
    t=np.arange(int(d*SR))/SR;return np.sin(2*np.pi*f*t)*np.exp(-t*170)
def ding(m=81):
    t=np.arange(int(1.5*SR))/SR;return sum(a*np.sin(2*np.pi*hz(m)*r*t)*np.exp(-t*(3+r)) for r,a in((1,1),(2.01,.4),(3.9,.16)))
def riser(d):
    n=int(d*SR);t=np.linspace(0,1,n);return bp(rg.normal(size=n),700,5000)*t**3
def ticks(a,b,n,g=.09):
    for k in range(n): add(F,tick(2000+500*k/n),a+(b-a)*k/n,g,rg.uniform(-.3,.3))
for l in ('03','04','05','07','08','10','12','13','15'): add(F,whoosh(),L[l]['s']-.45,.5)
o=wt('01','onze');ticks(.05,o+.1,11,.13);add(F,impact(),0,.35);add(F,impact(),o+.15,.6)
for k in range(26): add(F,kick(90,.12),.2+k*.095,.05,rg.uniform(-.7,.7))
l2=L['02'];ticks(l2['s']+.1,wt('02','complètes'),28);add(F,impact(),wt('02','jour'),.3)
q=wt('03','quatre');ticks(q,q+1.4,18);add(F,ding(76),q+1.4,.1)
q=wt('04','soixante');ticks(q,q+1.15,30);q=wt('04','onze');ticks(q-.4,q+.2,11);add(F,impact(),q+.2,.55)
for k in range(16): add(F,whoosh(.16),L['05']['s']-.3+k*(L['06']['s']-L['05']['s']+.3)/16,.16)
e=L['06']['e']
for k in range(3): add(F,tick(900,.09),e+.1+k*.53,.4)
s=L['07']['s'];add(F,impact(),s+.1,.5)
for w in('parents','amis','projets'): add(F,whoosh(),wt('09',w)-.75,.28)
add(F,riser(1.6),turn-1.6,.25);add(F,ding(81),wt('10','seule')-.4,.14)
q=wt('11','trois');ticks(hope,q+1,34);add(F,impact(),q+1,.45);add(F,ding(84),q+1,.12)
for w,m in(('sport',76),('langue',79),('projet',84)): add(F,ding(m),wt('12',w)-.15,.15);add(F,kick(),wt('12',w)-.2,.3)
q=L['14']['s']
for k in range(4): add(F,pluck(72+[0,4,7,12][k]),q+k*.3,.12)
q=wt('15','trois')
for k in range(3): add(F,tick(1100,.1),q+.9*k,.35);add(F,kick(),q+.9*k,.35)
add(F,whoosh(.6),wt('15','suivante')-.35,.4)
q=wt('16','choisis');add(F,riser(1.2),q-1.2,.18);add(F,impact(),q,.75);add(F,ding(81),q,.1)
add(F,tick(700,.05),end+1.55,.6)
# question silence: drop the music
T=np.arange(N)/SR
env=1-.88*np.clip(np.minimum((T-(e-.1))/.3,(L['07']['s']+.1-T)/.12),0,1)
env*=np.clip((end+1.6-T)/.06,0,1)
va=np.abs(v);k=int(.12*SR);cs=np.cumsum(np.pad(va,(k,k)));sm=(cs[2*k:]-cs[:-2*k])[:N]/(2*k)
duck=1-.5*np.clip(sm/.05,0,1)
def verb(x):
    n=int(1.8*SR);ir=rg.normal(size=n)*np.exp(-np.arange(n)/SR*4);ir=bp(ir,200,4500);ir/=np.sqrt((ir**2).sum());z=len(x)+n;return np.fft.irfft(np.fft.rfft(x,z)*np.fft.rfft(ir,z),z)[:len(x)]
M/=np.abs(M).max();F2=np.stack([f+.25*verb(f) for f in F])
off=np.clip((end+1.75-T)/.12,0,1)
vv=np.stack([v+.05*verb(v)]*2)
mix=vv*1.0+M*.42*env*duck+F2*.42*(1-.25*(1-duck))*off
mix=np.tanh(mix*1.05);(mix.T.astype(np.float32)).tofile('mix.f32')
subprocess.run('ffmpeg -v error -y -f f32le -ar 48000 -ac 2 -i mix.f32 -af loudnorm=I=-14:TP=-1.5:LRA=11 -ar 48000 mix.wav',shell=True,check=True)
r=lambda x:20*np.log10(np.sqrt((x**2).mean())+1e-9);act=sm>.02;print('voix',r(v[act]),'fond sous voix',r((mix-vv)[:,act]))
