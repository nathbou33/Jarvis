import sys,json,time,torch,os
import torchaudio as ta
torch.set_num_threads(2)
from chatterbox.mtl_tts import ChatterboxMultilingualTTS as M
ref,out,ids=sys.argv[1],sys.argv[2],sys.argv[3].split(',')
seed=int(sys.argv[4]) if len(sys.argv)>4 else 1
_l=torch.load; torch.load=lambda *a,**k:_l(*a,**{**k,'map_location':'cpu'})
m=M.from_pretrained(device='cpu')
L=dict(json.load(open('lines.json')))
for i in ids:
    torch.manual_seed(seed);t=time.time()
    kw={} if ref=='-' else dict(audio_prompt_path=ref)
    w=m.generate(L[i],language_id='fr',exaggeration=.55,cfg_weight=.4,temperature=.7,**kw)
    ta.save(f'{out}/{i}.wav',w,m.sr);print(out,i,w.shape[1]/m.sr,round(time.time()-t),flush=True)
