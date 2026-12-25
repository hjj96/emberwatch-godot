"""Rebuild Frontier's dry mono one-shots. The unmodified CC0 archives
go in the directory given as the first argument. Run from the project root.
Requires numpy, scipy, soundfile. These tools are not needed to run the game.
"""
from pathlib import Path
import io
import json
import sys
import zipfile

import numpy as np
from scipy import signal
import soundfile as sf

RATE = 44100
rng = np.random.default_rng(11607)
dest = Path("assets/frontier_audio")
dest.mkdir(parents=True, exist_ok=True)
library = {}
for name in ["rpg-audio", "impact-sounds","grunts"]:
    with zipfile.ZipFile(Path(sys.argv[1]) / (name + ".zip")) as z:
        for path in sorted(z.namelist()):
            if path.lower().endswith((".ogg",".wav")) and "Preview" not in path:
                library[Path(path).stem] = z.read(path)


def frames(sec):
    return int(round(RATE * sec))


def time(sec):
    return np.arange(frames(sec)) / RATE


def unit(a):
    return a / max(1e-8, max(abs(a.min()), abs(a.max())))


def fade(x, attack=.0015, release=.024):
    return x * np.minimum(1, np.arange(len(x))/max(1, frames(attack))) * np.minimum(
        1, np.arange(len(x))[::-1]/max(1, frames(release)))


def band(a, lo, hi):
    return signal.sosfilt(signal.butter(2, [lo, hi], btype="bandpass", fs=RATE, output="sos"), a)


def sample(key, speed=1., length=1.5, offset=0.):
    x, rate = sf.read(io.BytesIO(library[key]), always_2d=True)
    x = x.mean(axis=1)
    first = max(0, np.argmax(np.abs(unit(x)) > .028) - int(rate*.003))
    x = x[first + int(offset*rate):]
    size = int(len(x)*RATE/(rate*speed))
    y = signal.resample(fade(x, .0005, .012), size)[:frames(length)]
    return unit(fade(y, .0005, .02))


def mix(*layers):
    # Each layer is a dry mono sound, or (gain, delay, sound).
    layers = [(1., 0, a) if not isinstance(a, tuple) else a for a in layers]
    y = np.zeros(max(frames(d)+len(x) for g, d, x in layers))
    for gain, d, x in layers:
        y[frames(d):frames(d)+len(x)] += gain*x
    return y


def body(hz, duration, ratio=1., attack=.0008, bend=.026):
    t = time(duration)
    phase = 2*np.pi*hz*(t + (ratio-1)*bend*(1-np.exp(-t/bend)))
    return fade(np.sin(phase)*np.exp(-5.4*t/duration), attack)


def air(duration, lo, hi, peak=0.):
    t = time(duration)
    env = np.where(t<peak, (t/max(peak, .001))**2, np.exp(-5.5*(t-peak)/(duration-peak)))
    return unit(fade(band(rng.normal(size=len(t)),lo,hi)*env, .0008))


def chime(hz, life=.64):
    # Irregular glass / metal modes of a single resonator.
    return mix(*[(amp, 0, body(hz*ratio, life*tail, 1.01, .003))
                 for ratio, amp, tail in [(1,.67,1),(2.014,.29,.77),(3.68,.16,.51),(5.14,.08,.23)]])


def grains(n, width, lo, hi, start=0.):
    return mix(*[(rng.uniform(.2,.8), start+rng.random()*width,
                  air(rng.uniform(.012,.065),lo,hi)) for _ in range(n)])


def effort(key, speed=1., length=1.):
    # Recorded non-verbal exertions from the CC0 archive, with room and
    # sub-bass removed. Different casts for the hero and the woodland raiders.
    x = sample(key,speed,length)
    last = np.flatnonzero(abs(x)>.019)[-1]
    return unit(fade(band(x[:last+frames(.052)],98,11900),.005,.046))


def impact(material, weight, i, speed=1., length=.6):
    return sample("impact%s_%s_%03d" % (material, weight, i%5), speed, length)


def weapon(i):
    wood = impact("Wood","medium",i)
    catch = impact("Metal","light",i,1.24,.17)
    latch = sample("metalLatch",1.3,.23)
    chip = sample("impactMining_%03d"%i,1.14,.27)
    glass = impact("Glass","light",i,1.18,.34)
    hiss = air(.33,1350,8800,.048)
    # Twisted cord: a short ratchet, the flex of the stave, a receding dart.
    bolt = mix((.63,0,catch),(.88,.012,wood),(.37,.018,body(163,.35,1.96)),
               (.24,.017,body(332,.29,1.65)),(.56,.021,air(.32,590,5700,.027)),(.46,.005,sample("chop",1.24,.2)))
    boom = mix(body(68,.64,2.52),(.75,0,air(.57,68,470)),(.45,0,air(.22,420,2100)),
               (.60,0,air(.14,2500,9500)),(.34,.036,air(.61,240,710)),(.23,.115,air(.56,115,480)))
    return {
        "ballista": bolt,
        "catapult": mix((.21,0,sample("creak%d"%(i+1),.73,.19)),(.38,.022,latch),
                        (1.,.075,impact("Wood","heavy",i,.89)),(.42,.083,body(97,.38,1.64)),
                        (.8,.066,air(.45,180,1780,.078)),(.22,.11,air(.36,840,5600))),
        "cannon": mix(boom,(.54,0,impact("Plate","heavy",i,.74,.38)),(.32,.08,grains(6,.12,3400,9100))),
        "mortar": mix((.53,0,latch),(.9,.034,boom),(.21,.061,body(260,.61,2.4,.035,.16))),
        "barrage": mix(bolt,(.74,.060,catch),(.37,.096,air(.3,430,4800)),(.49,.12,chip)),
        "stake": mix((.75,0,wood),(.66,.016,impact("Plank","medium",i,.81)),(.25,.03,body(125,.4,1.44)),(.4,.062,hiss)),
        "bow": mix((.8,0,catch),(.38,.012,body(301,.23,1.7)),(.56,.001,air(.27,1100,6600,.033))),
        "throw": mix((.45,0,sample("cloth%d"%(i+1),.85,.3)),air(.43,140,1100,.125),(.28,.11,hiss)),
        "bolt_hit": mix((.92,0,wood),(.74,0,impact("Punch","medium",i)),(.29,.006,chip)),
        "stone_hit": mix((.76,0,chip),(.65,0,impact("Plate","heavy",i,.73,.28)),(.43,.01,body(112,.28,1.72)),(.42,.015,grains(7,.145,880,4400))),
        "shell_hit": mix((.81,0,boom),(.5,0,chip),(.32,.041,grains(11,.31,810,5400)),(.38,.062,body(84,.51,1.5))),
        "ice_hit": mix((.72,0,glass),(.5,.015,chip),(.38,.04,grains(16,.17,3450,9600)),(.21,0,chime(1260,.37))),
        "fire_hit": mix((.88,0,air(.51,95,900)),(.46,.018,body(78,.42,1.74)),(.52,0,grains(13,.25,1800,7300))),
        "spark_hit": mix(air(.24,950,8300),(.62,.016,body(170,.21,5)),(.5,.05,grains(8,.11,3000,8900))),
        "acid_hit": mix((.84,0,impact("Soft","medium",i)),(.57,0,hiss),(.33,.03,body(362,.24,.31)),(.23,.12,body(534,.2,.4))),
        "magic_hit": mix((.72,0,glass),(.25,.004,chime(550,.42)),(.7,.02,air(.34,250,1760)),(.26,.02,body(185,.38,2.3))),
    }

def spells(i):
    shard = impact("Glass","medium",i,1.3,.28)
    whoosh = air(.41,335,2200,.062)
    static = grains(16,.19,2900,10200,.022)
    return {
        "frost": mix((.58,0,shard),(.48,.02,air(.48,2650,9500,.03)),(.33,.018,chime(1395,.49)),(.28,.11,static)),
        "flame": mix(air(.53,130,850,.048),(.39,.025,air(.34,850,6400,.045)),(.42,.04,static),(.27,.025,body(104,.4,1.6))),
        "storm": mix((.68,0,static),(.77,0,air(.23,440,4400)),(.6,.006,body(110,.29,5.1)),(.34,.056,air(.38,105,780))),
        "venom": mix((.53,0,air(.36,1900,8100,.028)),(.41,0,impact("Soft","medium",i)),(.32,.021,body(314,.26,.38)),(.24,.098,body(455,.24,.46)),(.17,.18,body(358,.23,.5))),
        "arcane": mix((.6,0,whoosh),(.26,0,body(660,.46,.39,.025,.048)),(.38,.057,chime(819,.56)),(.18,.1,shard)),
        "sun": mix((.33,0,whoosh),(.61,0,shard),(.3,.012,chime(902,.69)),(.18,.022,chime(1348,.49))),
        "void": mix(air(.44,160,1030,.13),(.36,.044,body(95,.52,3.8,.019,.082)),(.22,.072,body(212,.5,2.1)),(.38,.14,shard)),
        "swarm": mix(*[(.47,j*.048,air(.22,1200,4800,.023)) for j in range(4)],
                     (.14,.01,body(285,.46,.45)),(.11,.057,body(309,.4,.51))),
        "cast": mix(whoosh,(.31,.046,body(319,.39,.36,.031,.087)),(.32,.08,shard),(.2,.15,chime(688,.42))),
    }


def actors(i):
    step = sample("footstep%02d"%(i+1),.98,.31)
    grass = sample("footstep_grass_%03d"%i,1.12,.28)
    strap = sample("cloth%d"%(i+1),1.18,.27)
    armor = impact("Metal","light",i,1.2,.195)
    thump = impact("Punch","heavy",i,.93,.29)
    grit = impact("Soft","heavy",i,1.18,.31)
    dull = sample("dropLeather",1.17,.29)
    hurt = effort(["3grunt1","3grunt3","3grunt4","3grunt5"][i],1.13,.37)
    down = effort(["3yell11","3yell7","3yell8","3yell12"][i],1.10,.86)
    swing = effort(["1yell16","1yell15","1yell9","1yell14"][i],.84,.36)
    yelp = effort(["1yell6","1yell7","1yell13","1yell2"][i],.89,.36)
    groan = effort(["2yell7","1yell12","1yell11","2yell10"][i],.92,.75)
    return {
        "hero_step": mix((.76,0,step),(.41,.013,grass),(.2,.023,dull),(.06,.037,armor)),
        "foe_step": mix((.63,0,grass),(.41,.015,sample("footstep%02d"%(i+5),.94,.27)),(.28,.004,grit)),
        "hero_attack": mix((.55,0,strap),air(.29,194,1630,.087),(.35,.047,air(.21,1600,7900,.056)),(.19,.084,sample("knifeSlice",1.25,.25))),
        "heroContact": mix(thump,(.49,.004,armor),(.45,.01,impact("Wood","medium",i,.94,.33))),
        "axeContact": mix(thump,(.37,0,sample("chop",1.23,.25)),(.58,.018,grit),(.18,.008,armor)),
        "hero_hurt": mix((.66,0,dull),(.72,.017,hurt),(.25,.019,strap)),
        "hero_death": mix((.78,0,down),(.37,.26,strap),(.76,.38,dull),(.41,.41,armor)),
        "foe_attack": mix(air(.34,240,1840,.095),(.32,.012,swing),(.37,.091,strap)),
        "foe_hurt": mix((.53,0,grit),(.37,.015,yelp),(.26,.021,air(.23,780,3800))),
        "foe_death": mix((.51,.01,groan),(.35,0,strap),(.66,.27,grit),(.29,.31,grass)),
        "chitter": mix(air(.21,1600,5600,.018),(.34,0,body(1330,.18,.58)),(.38,.063,body(1200,.2,.72)),(.4,.094,grit)),
        "carapace": mix((.6,0,armor),(.79,0,grit),(.58,.046,air(.31,720,3500)),(.37,.026,body(520,.26,1.92))),
        "slam": mix((.83,0,impact("Wood","heavy",i,.67)),(.68,.012,air(.52,84,750)),(.6,0,body(58,.69,2.75)),(.4,.042,grains(17,.28,440,4500))),
        "land": mix((.7,0,grit),(.68,.02,step),(.45,.026,grass),(.31,.03,body(95,.38,1.34))),
    }


def building(i):
    timber = impact("Wood","heavy",i,.93)
    plank = impact("Plank","medium",i+1,1.15,.28)
    chip = sample("impactMining_%03d"%i,.91,.34)
    latch = sample("metalLatch",1.12,.29)
    stone = impact("Plate","heavy",i,.74,.34)
    creak = sample("creak%d"%(i+1),.68,.37)*.53
    dust = grains(12,.21,860,4850)
    return {
        "wood_hit": mix((.86,0,timber),(.36,.027,plank),(.12,.03,dust)),
        "build_wood": mix((.58,0,plank),(.94,.119,timber),(.32,.138,creak),(.31,.19,latch)),
        "build_stone": mix((.54,0,chip),(.71,.096,stone),(.64,.093,body(89,.42,1.66)),(.39,.098,dust),(.32,.18,chip)),
        "build_rig": mix((.39,0,creak),(.75,.041,timber),(.7,.14,latch),(.4,.21,impact("Metal","light",i))),
        "repair": mix((.59,0,plank),(.75,.117,chip),(.41,.216,latch),(.18,.22,chime(1070,.39))),
        "dismantle": mix(latch,(.51,.045,creak),(.74,.188,plank),(.34,.204,dust)),
        "collapse_wood": mix((.94,0,timber),(.59,.032,creak),(.74,.11,plank),(.52,.23,timber),(.46,.29,dust),(.37,.41,plank)),
        "collapse_stone": mix((.74,0,stone),(.58,.028,body(72,.71,2.1)),(.58,.052,chip),(.53,.18,stone),(.53,.21,dust),(.35,.37,chip),(.29,.46,dust)),
        "tree_fall": mix((.89,0,sample("chop",.82)),(.73,.04,creak),(.44,.16,air(.72,410,5900,.24)),(.89,.41,timber),(.42,.42,body(69,.6,1.91)),(.28,.48,plank)),
        "rock_break": mix((.8,0,chip),(.39,.035,stone),(.54,.16,dust),(.52,.024,body(94,.45,1.96)),(.32,.24,chip)),
    }


def badges():
    click = sample("metalClick",1.2,.16)
    metal = impact("Metal","medium",1,1.25,.34)
    coin = sample("handleCoins",1.1,.24)
    latch = sample("metalLatch",1.26,.24)
    roll = air(.41,395,2800,.095)
    return {
        "coin": mix(coin,(.42,.022,chime(1538,.27))),
        "card": mix(sample("bookFlip1",1.4,.21),(.39,.081,click),(.19,.093,chime(930,.25))),
        "level": mix((.57,0,roll),(.36,.044,click),(.45,.046,chime(710,.73)),(.24,.11,chime(1428,.54))),
        "fuse": mix((.68,0,latch),(.73,.03,roll),(.46,.115,metal),(.47,.12,chime(561,.77)),(.29,.18,chime(1114,.57))),
        "boost_damage": mix((.61,0,metal),(.92,.032,sample("drawKnife1",1.18,.41)),(.38,.04,chime(496,.5))),
        "boost_rate": mix((.88,0,click),(.67,.071,click),(.41,.128,click),(.36,.145,chime(860,.47))),
        "boost_range": mix((.61,0,roll),(.43,.025,body(920,.48,.42,.023,.106)),(.33,.159,chime(1209,.55))),
    }

def forest_detail(i):
    # Local, sporadic accents over the existing wind, stream and camp loops.
    brush = sample("footstep_grass_%03d"%i,.72,.44)
    cloth = sample("cloth%d"%(i+1),.68,.37)
    return {
        "brush": mix((.58,0,band(brush,1200,9300)),(.32,.08,band(cloth,1600,9700)),
                     (.32,.186,band(brush[::-1],1200,9400))),
        "ember_pop": mix((.76,0,air(.041,880,6400)),(.22,.003,body(345,.052,2.1)),
                         (.25,.046,air(.044,1300,8900)),(.23,.092,grains(5,.116,840,7600))),
        "finch": mix(body(2710,.115,.56,.019,.027),(.41,.016,body(5230,.102,.63,.01,.03)),
                     (.74,.153,body(1990,.166,1.51,.018,.062))),
    }

def master(x):
    # Subtle early reflections. Preserve the direct transient for localisation.
    x = mix(x, (.064,.019,x), (.047,.033,x), (.027,.049,x))
    x = band(x, 42, 15600)
    x = x[:np.flatnonzero(abs(unit(x))>.0007)[-1]+frames(.018)]
    x = fade(x,.0006,.014)
    # Equalise loudness over the strongest 100 ms. Limit individual sample
    # peaks before the engine applies positional attenuation and headroom.
    square = np.cumsum(x*x)
    n = min(frames(.1),len(x)-1)
    hot = np.sqrt((square[n:]-square[:-n]).max()/n)
    return x * min(.51 / abs(x).max(), .102 / hot)


def atmosphere():
    # Crossfade the start from the matching end of a longer, continuous bed.
    # No leading/trailing fade to silence, and no identical loop periods.
    local = np.random.default_rng(128513)

    def airband(t, low, high):
        y = band(local.standard_normal(len(t)), low, high)
        return y / y.std()

    def detail(y, at, shape, gain):
        lo = frames(at)
        n = min(len(shape), len(y)-lo)
        y[lo:lo+n] += shape[:n]*gain

    def write(name, y, level):
        skip, blend = frames(.09), frames(.75)
        y = y[skip:]
        a = np.linspace(0, np.pi/2, blend)
        y[:blend] = np.sin(a)*y[:blend] + np.cos(a)*y[-blend:]
        y = y[:-blend].copy()
        y -= y.mean()
        y *= min(.69 / abs(y).max(), level/y.std())
        sf.write(dest / (name+".wav"), y, RATE, subtype="PCM_16")

    t = time(8.47)
    gust = .7 + .25*np.sin(t*1.3) + .09*np.sin(t*3.1)
    sky = (airband(t,105,347)*.55 + airband(t,330,1320)*.43)*gust
    sky += .16*airband(t,920,5700)*(.62+.37*np.sin(t*3.13))
    # A quiet, shifting whistle between the trunks.
    wh = signal.sosfilt(signal.butter(4, [503,550], fs=RATE, btype="bandpass",output="sos"),local.normal(size=len(t)))
    sky += .042*wh/wh.std()*np.maximum(0,np.sin(1.76*t))
    write("wind", sky, .091)

    t = time(7.23)
    coals = airband(t,105,410)*(.14+.035*np.sin(t*5.2))+.04*airband(t,850,5900)
    # A log shifts, then small coals split and settle. Most pops are tiny.
    for i in range(354):
        p = local.uniform(0,7.1)
        u = time(local.uniform(.011,.073))
        crack = airband(u,local.uniform(370,2300),local.uniform(3500,10200))
        crack += np.sin(2*np.pi*u*local.uniform(185,690))
        crack = fade(crack*np.exp(-u*6/u[-1]),.00035,.002)
        detail(coals,p,crack,local.uniform(.12,.95)**2*(.7+.3*np.sin(p*4.6)))
    write("embers", coals, .053)

    t = time(8.01)
    current = airband(t,210,950)*.36 + airband(t,920,6200)*.19
    current *= .82+.09*np.sin(t*3.5)+.055*np.sin(t*8.81)
    # Small bubbles resonate higher as they shrink.
    for i in range(705):
        p = local.uniform(0,7.99)
        f = local.uniform(380,2800)
        bubble = body(f,local.uniform(.019,.087),local.uniform(.54,.91),.0014,.016)
        detail(current,p,bubble,local.uniform(.08,.92)**2)
    write("creek", current, .063)


def export():
    table = {}
    groups = {"rigs": [weapon(i) for i in range(2)], "spells": [spells(i) for i in range(2)],
              "actors": [actors(i) for i in range(4)], "yard":[building(i) for i in range(2)],
              "cards":[badges()], "grove":[forest_detail(i) for i in range(3)]}
    for category, takes in groups.items():
        name = category
        rows, audio, size, number = {}, [], 0, 0
        for key in takes[0]:
            waves = [master(variant[key]) for variant in takes]
            if size + sum(map(len,waves)) > 345000:
                sf.write(dest / (name + ".wav"), np.concatenate(audio), RATE, subtype="PCM_16")
                table[name] = rows
                number += 1
                name = category + str(number)
                rows, audio, size = {}, [], 0
            rows[key] = []
            for x in waves:
                rows[key].append([size, len(x)])
                audio.append(x)
                size += len(x)
        sf.write(dest / (name + ".wav"), np.concatenate(audio), RATE, subtype="PCM_16")
        table[name] = rows
    with open("data/frontier-sound.json", "w", encoding="utf-8", newline="\n") as f:
        json.dump(table, f, separators=(",",":"))
        f.write("\n")


if __name__ == "__main__":
    export()
    atmosphere()
