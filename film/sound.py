# The film's soundtrack: a pad, an arpeggio, and clicks on the frames where scene.py presses something. sound.py OUT.wav
import sys, wave
import numpy as np
R=48000; T=28.0; n=int(R*T); t=np.arange(n)/R; L=np.zeros(n); Rr=np.zeros(n); rng=np.random.default_rng(4)
hz=lambda m:440*2**((m-69)/12)
def env(a,b,at,rl): return np.clip((t-a)/at,0,1)*np.clip((b-t)/rl,0,1)
# warm detuned pad, four chords
for k,ch in enumerate(((45,57,60,64,71),(41,57,60,64,67),(48,55,60,64,71),(43,55,59,62,69))):
    a=k*6.6-.6; b=a+8.2; e=env(a,b,1.8,2)**1.5
    for m in ch:
        for d,p in ((-.05,.3),(.05,.7),(0,.5)):
            f=hz(m+d); w=sum(np.sin(2*np.pi*f*h*t+rng.random()*6)/h**2.1 for h in range(1,6)); L+=e*w*(1-p)*.05; Rr+=e*w*p*.05
# soft arpeggio
seq=[69,76,72,79,76,84,79,72]
for i in range(int(T/.275)-6):
    a=i*.275+1.2; m=seq[i%8]+(0,-4,-5,-2)[min(3,int(a/6.6))]; j=int(a*R); N=int(.9*R); 
    if j+N>n: break
    s=np.arange(N)/R; x=np.sin(2*np.pi*hz(m)*s+1.4*np.exp(-s*9)*np.sin(4*np.pi*hz(m)*s))*np.exp(-s*5.5)*.035; p=.5+.35*np.sin(i*.9); L[j:j+N]+=x*(1-p); Rr[j:j+N]+=x*p
def click(f,g=.16,pitch=170):
    j=int(f/24*R); N=int(.09*R); s=np.arange(N)/R; x=(np.sin(2*np.pi*pitch*s)*np.exp(-s*60)+rng.normal(size=N)*np.exp(-s*420)*.5)*g; L[j:j+N]+=x; Rr[j:j+N]+=x
for f in (286,298,310,322,334,348): click(f)
click(372,.24,110)
for f in (424,440,546): click(f+3,.2,230)
for f in range(207,268,3): click(f,.035,900)
j=int(548/24*R); s=t[j:]-t[j]; x=np.sin(2*np.pi*(38*s+30*(1-np.exp(-s*3))/3*1))*np.exp(-s*1.3)*.3; L[j:]+=x; Rr[j:]+=x
d=int(.33*R)
for _ in range(3): L[d:]+=.28*Rr[:-d]; Rr[d:]+=.28*L[:-d]
f=np.clip(t/.8,0,1)*np.clip((T-t)/2.2,0,1); y=np.stack([L*f,Rr*f],1); y=np.tanh(y/np.abs(y).max()*1.3)*.75
w=wave.open(sys.argv[1],'wb'); w.setnchannels(2); w.setsampwidth(2); w.setframerate(R); w.writeframes((y*32767).astype('<i2').tobytes())
