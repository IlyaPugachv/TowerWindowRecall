"""Original procedural score and Foley for Tower Window Recall. No sampled material."""
import math, random, struct
from pathlib import Path
RATE = 48000
OUT = Path(__file__).resolve().parents[1] / 'TowerWindowRecall/TowerWindowRecall/Resources/Audio'
rng = random.Random(19030)
def caf(name, samples, channels, peak):
    maximum = max(abs(x) for x in samples) or 1
    gain = (10 ** (peak / 20)) / maximum
    pcm = bytearray()
    for value in samples:
        pcm.extend(struct.pack('<h', round(max(-1, min(1, value * gain)) * 32767)))
    # CAF LPCM: little-endian packed signed integer, frames per packet = 1.
    desc = struct.pack('>d4sIIIII', RATE, b'lpcm', 2, 2 * channels, 1, channels, 16)
    with (OUT / (name + '.caf')).open('wb') as f:
        f.write(b'caff' + struct.pack('>HH', 1, 0))
        f.write(b'desc' + struct.pack('>q', len(desc)) + desc)
        f.write(b'data' + struct.pack('>qI', len(pcm) + 4, 0) + pcm)
def tone(t, f, decay=16):
    return math.sin(2*math.pi*f*t) * math.exp(-decay*t)
def envelope(t, duration):
    return min(1, t/.004, max(0, (duration-t)/.004))
SFX = [('ui_tap',.08,240),('mark',.11,680),('unmark',.10,470),('round_start',.19,180),('recall_ready',.14,520),('check',.09,310),('crane_lift',.44,135),('floor_settle',.29,110),('stability_crack',.22,195),('collapse',.65,95),('district_complete',.64,523.25),('new_record',.52,659.25)]
for name, duration, freq in SFX:
    values=[]
    for i in range(round(duration*RATE)):
        t=i/RATE
        noise=rng.uniform(-1,1)
        if name in ('district_complete','new_record'):
            value=sum(tone(t-j*.15, freq*r, 9)*.35 for j,r in enumerate((1,1.25,1.5)) if t>=j*.15)
        elif name == 'collapse':
            value=sum((noise*.6+tone(t-j*.09, freq*(1+j*.12), 22))*.5*math.exp(-12*(t-j*.09)) for j in range(5) if t>=j*.09)
        elif name == 'crane_lift':
            value=(math.sin(2*math.pi*(freq*t+70*t*t))*.35+noise*.1)*math.sin(math.pi*t/duration)**2
        elif name == 'stability_crack':
            value=noise*.65*math.exp(-30*t)+tone(t,freq,24)*.3
        elif name == 'floor_settle':
            value=tone(t,freq,17)*.7+tone(t,880,19)*.12+noise*.18*math.exp(-40*t)
        else:
            value=tone(t,freq,24)+tone(t,freq*2.7,45)*.15+noise*.08*math.exp(-65*t)
        values.append(value*envelope(t,duration))
    caf('wr_sfx_'+name, values, 1, -3.2)
# 20 bars, 100 BPM, 4/4 = 48 seconds. Event tails wrap at the exact sample boundary.
frames=2304000
music=[0.0]*(frames*2)
chords=[(48,52,55),(45,48,52),(53,57,60),(55,59,62),(48,55,60)]
melody=[72,76,79,76,74,72,69,67,72,74,76,79,81,79,76,74,72,67,64,67]
def note(start, midi, duration, amplitude, pan, metal=False):
    freq=440*2**((midi-69)/12)
    for i in range(round(duration*RATE)):
        t=i/RATE
        env=min(1,t/.008)*math.exp(-t*(4.5 if metal else 3.2))*max(0,min(1,(duration-t)/.04))
        v=(math.sin(2*math.pi*freq*t)+.18*math.sin(2*math.pi*freq*(2.76 if metal else 2)*t))*env*amplitude
        pos=((round(start*RATE)+i)%frames)*2
        music[pos]+=v*(1-pan)*.7
        music[pos+1]+=v*pan*.7
for bar in range(20):
    start=bar*2.4
    chord=chords[(bar//4)%5]
    for beat in range(4):
        note(start+beat*.6,chord[beat%3],1.3,.16,.35)
        if beat%2==0: note(start+beat*.6,chord[0]-12,.7,.15,.5)
    note(start+.3,melody[bar],1.5,.14,.67,True)
    if bar%2==0: note(start+1.5,melody[(bar+3)%20],1.1,.09,.6,True)
caf('wr_music_tower_yard',music,2,-6.2)
print('Created 12 original effects and 48-second stereo score')
