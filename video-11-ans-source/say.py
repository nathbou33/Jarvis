import torch,time,soundfile as sf,json,sys
from qwen_tts import Qwen3TTSModel as Q
torch.set_num_threads(4)
m=Q.from_pretrained('Qwen/Qwen3-TTS-12Hz-1.7B-Base',device_map='cpu',dtype=torch.bfloat16)
L=dict(json.load(open('lines2.json')));j=lambda *i:' '.join(L[k] for k in i)
p=m.create_voice_clone_prompt(ref_audio='q1/h1.wav',ref_text=j('01','02','05'))
P=[['01','02','03','04'],['05','06'],['07','08','09'],['10','11','12'],['13','14','15','16']]
json.dump(P,open('pass.json','w'))
for seed in (1,2):
    torch.manual_seed(seed);t=time.time()
    w,sr=m.generate_voice_clone(text=[j(*x) for x in P],language=['French']*5,voice_clone_prompt=p)
    for k,x in enumerate(w): sf.write(f'q2/{seed}_{k}.wav',x,sr)
    print(seed,[round(len(x)/sr,1) for x in w],time.time()-t,flush=True)
