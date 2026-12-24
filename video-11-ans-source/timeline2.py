import json,subprocess,re,difflib,unicodedata,numpy as np
from faster_whisper import WhisperModel
SR=48000;L=dict(json.load(open('lines2.json')));P=json.load(open('pass.json'));GAP=[.75,2.3,1.15,1.0,2.6]
m=WhisperModel('small',compute_type='int8',cpu_threads=4)
n=lambda s:re.sub(r'\W','',unicodedata.normalize('NFD',s.lower()).encode('ascii','ignore').decode())
t=.15;out=[];V=np.zeros(SR*95)
for pi,ids in enumerate(P):
    a=np.frombuffer(subprocess.run(['ffmpeg','-v','error','-i',f'q2/1_{pi}.wav','-af','highpass=f=55,equalizer=f=250:t=q:w=1:g=-1.5,equalizer=f=4500:t=q:w=.8:g=2,acompressor=threshold=-24dB:ratio=2:attack=15:release=250','-ac','1','-ar',str(SR),'-f','f32le','-'],capture_output=True).stdout,np.float32).astype(float)
    h=480;r=np.sqrt(np.array([(a[i:i+h]**2).mean() for i in range(0,len(a)-h,h)]));on=np.where(r>r.max()*.02)[0]
    a=a[max(0,on[0]*h-2400):on[-1]*h+9600].copy();f=960;a[:f]*=np.linspace(0,1,f);a[-4800:]*=np.linspace(1,0,4800)
    act=np.abs(a)>.01;a*=.12/np.sqrt((a[act]**2).mean());d=len(a)/SR
    a16=np.interp(np.arange(0,d,1/16000),np.arange(len(a))/SR,a).astype(np.float32)
    ws=[w for s in m.transcribe(a16,language='fr',word_timestamps=True)[0] for w in s.words]
    tk=[]
    for i in ids:
        for k in L[i].split():
            if k in('?','!',':'):tk[-1][1]+='\u00a0'+k
            else:tk.append([i,k])
    A=[n(k) for _,k in tk];num={'11':'onze','4':'quatre','4h30':'quatreheuresetdemie','68':'soixantehuit','365':'troiscentsoixantecinq','3':'trois','demi':'demie'}
    asr=[(num.get(n(w.word),n(w.word)),w.start,w.end) for w in ws if n(w.word)]
    ca=''.join(A);cb=''.join(x[0] for x in asr);own=[(j,c/len(x[0])) for j,x in enumerate(asr) for c in range(len(x[0]))]
    first={};p=0
    for j,x in enumerate(A):first[p]=j;p+=len(x)
    T=[None]*len(A);hit=0
    for b in difflib.SequenceMatcher(None,ca,cb,False).get_matching_blocks():
        for q in range(b.size):
            if b.a+q in first:
                j,fr=own[b.b+q];T[first[b.a+q]]=asr[j][1]+fr*(asr[j][2]-asr[j][1]);hit+=1
    kn=[j for j in range(len(A)) if T[j] is not None]
    T=np.maximum.accumulate(np.interp(range(len(A)),kn+[len(A)],[T[k] for k in kn]+[d]))
    for q,i in enumerate(ids):
        J=[j for j in range(len(tk)) if tk[j][0]==i];nx=J[-1]+1
        # end of line = last voiced frame before next line
        en=T[nx] if nx<len(tk) else d;R=np.sqrt(np.array([(a[int(x*SR):int(x*SR)+h]**2).mean() for x in np.arange(T[J[-1]],en-.01,.01)]))
        vo=np.where(R>.012)[0];e=T[J[-1]]+(vo[-1]*.01+.05 if len(vo) else .3)
        out.append(dict(id=i,s=round(t+T[J[0]],3),e=round(t+e,3),w=[[tk[j][1],round(t+T[j],3)] for j in J]))
    k=int(t*SR);V[k:k+len(a)]+=a;print(pi,hit,len(A),round(t,2),round(d,2));t+=d+GAP[pi]
json.dump(dict(dur=round(t,2),lines=out),open('tl.json','w'),ensure_ascii=False)
V[:int(t*SR)].astype(np.float32).tofile('voice.f32')
for l in out:print(l['id'],l['s'],l['e'],' '.join(f'{w}@{x:.1f}' for w,x in l['w']))
