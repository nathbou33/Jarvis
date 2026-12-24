import json,subprocess,re,difflib,unicodedata,numpy as np,os
from faster_whisper import WhisperModel
SR=48000
gap={'01':.55,'02':.65,'03':.35,'04':.8,'05':.35,'06':1.9,'07':.8,'08':.45,'09':1.0,'10':.55,'11':.7,'12':.8,'13':.35,'14':.8,'15':.45,'16':2.2}
L=json.load(open('lines.json'));m=WhisperModel('small',compute_type='int8',cpu_threads=4)
n=lambda s:re.sub(r'\W','',unicodedata.normalize('NFD',s.lower()).encode('ascii','ignore').decode())
t=.25;out=[];voice=np.zeros(SR*90,np.float32)
for i,txt in L:
    r=subprocess.run(['ffmpeg','-v','error','-i',f't1/{i}.wav','-af','silenceremove=start_periods=1:start_threshold=-42dB,areverse,silenceremove=start_periods=1:start_threshold=-42dB,areverse,highpass=f=70,equalizer=f=120:t=q:w=1:g=2.5,equalizer=f=3500:t=q:w=1:g=2,atempo=1.06,acompressor=threshold=-20dB:ratio=3:attack=5:release=90,loudnorm=I=-16:TP=-2','-ac','1','-ar',str(SR),'-f','f32le','-'],capture_output=True)
    a=np.frombuffer(r.stdout,np.float32);d=len(a)/SR
    a16=np.interp(np.arange(0,d,1/16000),np.arange(len(a))/SR,a).astype(np.float32)
    segs=list(m.transcribe(a16,language='fr',word_timestamps=True)[0])
    ws=[w for s in segs for w in s.words]
    toks=txt.split();toks2=[]
    for k in toks:
        if k in('?','!',':') and toks2: toks2[-1]+='\u00a0'+k
        else: toks2.append(k)
    asr=[(n(w.word),w.start) for w in ws if n(w.word)]
    A=[n(k) for k in toks2];T=[None]*len(A)
    # split apostrophes: match on char stream
    ca=''.join(A);cb=''.join(x for x,_ in asr);own=[j for j,(x,_) in enumerate(asr) for _c in x]
    first={};p=0
    for j,x in enumerate(A): first[p]=j;p+=len(x)
    for bl in difflib.SequenceMatcher(None,ca,cb,False).get_matching_blocks():
        if bl.size<2: continue
        for q in range(bl.size):
            if bl.a+q in first:T[first[bl.a+q]]=asr[own[bl.b+q]][1]
    T[0]=0
    known=[j for j in range(len(A)) if T[j] is not None]
    T=[float(np.interp(j,known+[len(A)],[T[k] for k in known]+[d])) for j in range(len(A))]
    T=list(np.maximum.accumulate(T))
    out.append(dict(id=i,s=round(t,3),e=round(t+d,3),w=[[k,round(t+x,3)] for k,x in zip(toks2,T)]))
    s0=int(t*SR);voice[s0:s0+len(a)]+=a
    print(i,round(t,2),round(d,2),' '.join(s.text for s in segs))
    t+=d+gap[i]
json.dump(dict(dur=round(t,2),lines=out),open('tl.json','w'),ensure_ascii=False)
voice[:int(t*SR)].tofile('voice.f32');print('DUR',t)
