import torch,time,soundfile as sf,json
from qwen_tts import Qwen3TTSModel as Q
torch.set_num_threads(4);torch.manual_seed(4)
m=Q.from_pretrained('Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign',device_map='cpu',dtype=torch.bfloat16)
L=dict(json.load(open('lines2.json')));T=' '.join(L[i] for i in('01','02','05'))
D={'h1':"Voix d'homme française native, 35 ans, grave, chaude et apaisante. Ton intime et posé, comme une confidence le soir, proche du micro. Débit calme et fluide, naturel, jamais robotique ni publicitaire.",
'h2':"A native French male narrator in his forties with a deep, velvety, soothing voice. Calm documentary narration, soft and close to the microphone, smooth flowing delivery, gentle emotion, natural breathing.",
'f1':"Voix de femme française native, 30 ans, douce, chaleureuse et apaisante, légèrement grave. Ton intime et calme, débit fluide et naturel, comme une histoire racontée le soir."}
t=time.time();w,sr=m.generate_voice_design(text=[T]*3,language=['French']*3,instruct=list(D.values()))
for k,x in zip(D,w): sf.write(f'q1/{k}.wav',x,sr);print(k,len(x)/sr)
print('t',time.time()-t)
