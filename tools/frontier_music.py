"""Frontier. Four original instrumental miniatures with separate combat parts.
Render with python tools/frontier_music.py PATH_TO_VCSL. See docs/frontier-audio.md.
"""
import re
import sys
from pathlib import Path
from functools import lru_cache

import numpy as np
from scipy import signal
import soundfile as sf

RATE = 44100
DEST = Path("assets/frontier_music")
LIB = Path(sys.argv[1])
files = {p.stem: p for p in LIB.rglob("*.wav")}
notes = {"folk": {}, "harp": {}, "pipe": {}}
patterns = {
    "harp": r"EWHarp_Normal_(D1|G#1|C2|E2|A#2|D3|F#3|C4|E4|G#4)_v2_RR1",
    "folk": r"Strumstick_Finger_Str._Main_(D2|G2|B2|D3|F#3|A3|C#4|E4)_vl2_rr1",
    "pipe": r"TenRecorder_Sus_(C3|E3|G#3|C4|D4|F#4)_rr1_Main"
}
for family, pattern in patterns.items():
    for key in files:
        found = re.fullmatch(pattern, key)
        if found:
            name = found[1]
            midi = 12*(int(name[-1])+2)+"C D EF G A B".index(name[0])+int("#" in name)
            notes[family][midi] = key

# 6/8, dotted quarter tempo. Each row holds eight bars of harmony and melody.
# 1 is the tonic, a dash sustains a note and a dot leaves breathing space.
# The numbered figures describe melody independently from the chord tones.
MAJOR = [0,2,4,5,7,9,11]
DORIAN = [0,2,3,5,7,9,10]
MIXO = [0,2,4,5,7,9,10]
PIECES = {
    "lantern": (94,62,MAJOR,[
        ("11462551","...... ...... ...... ...12. 4-6.54 3--2-1 2--.32 1--..."),
        ("16413521","3-5.31 6--5-3 4-6.8- 5--... ...3-5 7-5.32 4-2.32 1---.."),
        ("64413551","6--.78 9-8.64 6---54 3--... ...... ...5-3 2-4.32 1--..."),
        ("16412551","3-5.31 6--8-6 4-6.87 5--..3 4-6.54 2--.32 7-52-7 8----.")]),
    "ferry": (102,62,DORIAN,[
        ("17144751","1-2.53 4--2-- 3-5.87 6--... ..64-6 5-4.21 2--5-3 1---.."),
        ("31744251","...... ...5-3 2-4.72 6--4-- 6--8-6 4-2.46 5----. ......"),
        ("41431751","4--.56 5-3.21 4-6.86 5--... 8--.75 4-2.42 5-3.52 1--..."),
        ("17144251","...... ...... 3-5.87 6--4-6 8-6.54 2--..4 5-2.32 1----.")]),
    "bramble": (98,57,MIXO,[
        ("14715141","...5-6 8--.68 7--.54 5--... ...... ...... ...... ....53"),
        ("41457151","4-6.86 5--..3 4-6.54 2--..5 7--.97 8-5.31 2---32 1---.."),
        ("64317451","6-8.9- 8--6-4 5--3-2 1--... ...47- 6-4.68 9--7-5 8--..."),
        ("14715741","...... ...6-8 7--.54 5--.35 9-7.52 4--.72 6-4.65 8----.")]),
    "watch": (106,55,MAJOR,[
        ("15413351","8--.53 2-5.72 4--6-4 5--... ...... ..35-7 9-7.57 8--..."),
        ("61412551","6-8.65 3--.21 4-6.64 5---.. 4-2.46 5-2..5 7---9- 8--..."),
        ("43614521","...... ...... ...... ...5-3 4-6.86 7--5-2 4-2.32 1--..."),
        ("15412651","8--.53 2-5.72 4--6-4 5--... 2-4.66 8-6.53 2-5.97 8----.")]),
}


@lru_cache(None)
def load(key):
    x, rate = sf.read(files[key], always_2d=True)
    x = x.mean(axis=1)
    head = .016 if "Recorder" in key else .002
    x = x[max(0,np.argmax(abs(x)>.047*abs(x).max())-int(head*rate)):int(3*rate)]
    return signal.resample_poly(x, RATE, rate)


@lru_cache(None)
def pitched(part, midi):
    if part in notes:
        root = min(notes[part], key=lambda q: abs(q-midi))
        a = load(notes[part][root])
        # The folk instrument is doubled in octaves. Retain the resonant body.
        speed = 2**((midi-root)/12)
        a = signal.resample(a, int(len(a)/speed))
    else:
        a = load(part)
    low = 46 if part=="harp" else 115 if part=="folk" else 170 if part=="pipe" else 61
    high = 4400 if part=="folk" else 6600 if part=="pipe" else 11900
    a = signal.sosfilt(signal.butter(2,[low,high],btype="bandpass",fs=RATE,output="sos"),a)
    return a / max(abs(a).max()/6, np.mean(a[:6300]**2)**.5)


def render(name, bpm, tonic, scale, rows, seed):
    rng = np.random.default_rng(seed)
    tick = 20/bpm
    duration = 192*tick+2.2
    duo = [np.zeros((int(duration*RATE),2)) for _ in range(2)]

    def degree(n):
        return tonic+scale[(n-1)%7]+12*((n-1)//7)

    def put(at, part, pitch, strength, length, pan, layer=0):
        pos = round((.09+at*tick+rng.uniform(-.011,.011))*RATE)
        a = pitched(part, pitch)
        speed = rng.uniform(.997,1.003)
        times = np.arange(min(round(length*tick*RATE),int((len(a)-2)/speed)))
        t = times/RATE
        index = times*speed
        left = index.astype(int)
        y = a[left]+(a[left+1]-a[left])*(index-left)
        if part=="pipe":
            y *= np.clip(t/.033,0,1)*(.94+.06*np.sin(t*30))
        if part=="folk": y *= np.exp(-t*3)
        release = min(.16,t[-1]*.43)
        y *= np.clip(t/.001,0,1)*np.sin(1.5708*np.clip((t[-1]-t)/release,0,1))**2
        y *= strength*rng.uniform(.89,1.06)
        duo[layer][pos:pos+len(y)] += y[:,None]*np.sqrt([.5-.5*pan,.5+.5*pan])

    for section, (chords, phrase) in enumerate(rows):
        for bar, (ch, tune) in enumerate(zip(chords,phrase.split(),strict=True)):
            assert len(tune)==6
            start = (8*section+bar)*6
            root = int(ch)
            end = bar==7
            final = section==3 and end
            bass = degree(root)-12
            if bass>52: bass -= 12
            triad = sorted((degree(root+i)-54)%12+54 for i in [0,2,4])
            put(start,"harp",bass,.72,6.6 if end else 4.3,-.08)
            if not end and (bar+seed)%3 and section!=2:
                put(start+3,"harp",bass+7,.36,2.38,.05)
            # Vary the finger pattern and leave an empty half bar at cadences.
            pattern = [(0,2,4,5),(0,1,3,5),(1,2,3),(0,2,3,4)][(seed+bar//2+section)%4]
            for i, t in enumerate(pattern):
                if end and t>=3: break
                idx = (i+section+seed)%3
                put(start+t,"folk",triad[idx],.27 if t%3==0 else .17,2.2,-.4)
            if not end and (bar+section)%4!=2:
                put(start+3,"harp",triad[2]+12,.27,4.2,.52)
            for i,c in enumerate(tune):
                if not c.isdigit(): continue
                pitch = degree(int(c))
                length = 1+len(tune[i+1:])-len(tune[i+1:].lstrip("-"))
                if (section+seed)%3==0 or (pitch>=77 and length==1):
                    put(start+i,"harp",pitch,.57,length+1.7,.3)
                else:
                    put(start+i,"pipe",pitch,.38 if length==1 else .44,length*(.84 if length==1 else .955),.12)
            if tune=="......":
                answer = [(1,1),(3,2),(4,1)] if bar%2==0 else [(2,0),(3,1)]
                for t,k in answer[:2 if end else 3]:
                    put(start+t,"harp",triad[k]+12,.36,3.8,.47)
            # A second, synchronized player adds hand drum, off-beat strokes
            # and shaker only during waves. Both files keep identical tails.
            for t,side,muted,level in [(0,"L","",.82),(2,"S","Muted",.24),(3,"S","",.56),(5,"L","Muted",.36)]:
                if final and t>0 or end and t==5 or t==2 and (bar+section)%3: continue
                if section==2 and bar<4 and t!=0: continue
                drum = f"HDrum{side}_Hit{muted}_v2_rr{1+(section+bar+t)%2}_Sum"
                put(start+t,drum,0,level,2.4,-.14,1)
            if final: continue
            for t in (0,2,3,5):
                if end and t>=3: break
                way = "Down" if t%3==0 else "Up"
                if section!=2 or bar>3:
                    put(start+t,"Mid_ShakerLowFaster_"+way+"_rr1",0,.052 if t%3 else .08,1.2,.53,1)
            if bar in (3,6):
                put(start+3,"Tamb1_Hit_v1_rr1_Mid",0,.066,2.1,.38,1)
            for t in ([3] if bar%2 else [2,3,5]):
                if end: continue
                for index,num in enumerate(triad):
                    put(start+t+.055*index,"folk",num,.16 if t==3 else .097,1.22,-.27,1)

    for layer, stereo in enumerate(duo):
        # Short stereo reflections with a soft diffuse tail.
        t = np.arange(int(RATE*.78))/RATE
        for chan in range(2):
            ir = rng.normal(size=len(t))*np.exp(-t*7.7)*(t>.025)
            ir = signal.sosfilt(signal.butter(1,[170,7200],btype="bandpass",fs=RATE,output="sos"),ir)
            ir *= (.126 if layer else .205)/np.linalg.norm(ir)
            ir[int((.019+.013*chan)*RATE)] += .12
            stereo[:,chan] += signal.fftconvolve(stereo.mean(axis=1), ir)[:len(stereo)]
        stereo *= min(.82/abs(stereo).max(),.134/np.mean(stereo**2)**.5)
        stereo[-RATE:] *= np.linspace(1.,0.,RATE)[:,None]
        path = DEST/(name+("beat" if layer else "")+".ogg")
        with sf.SoundFile(path, "w", RATE, 2, subtype="VORBIS", compression_level=.58) as track:
            for block in range(0,len(stereo),8192):
                track.write(stereo[block:block+8192])
        print(path.name,duration,path.stat().st_size,round(10*np.log10(np.mean(stereo**2)),1))


if __name__=="__main__":
    DEST.mkdir(exist_ok=True,parents=True)
    for i, (name, arrangement) in enumerate(PIECES.items()):
        render(name,*arrangement,811+i)
