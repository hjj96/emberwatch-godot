"""Render creature one-shots with Frontier's existing CC0 source archives.

Run from the root with python tools/frontier_creatures.py PATH_TO_ARCHIVES.
Each family has one PCM reel. Offsets in the manifest are sample frames.
"""
import json
import numpy as np
import soundfile as sf

from frontier_sound import (RATE, air, band, body, dest, effort, fade, frames, grains,
                            impact, master, mix, rng, sample, time, unit)


def glide(x, end):
    """Slow the tail of a vocal gesture without looping its attack."""
    t = np.linspace(0, 1, len(x))
    return np.interp(np.cumsum(1 + (end-1)*t*t), np.arange(len(x)), x, right=0)


def throat(key, speed, length, rasp, end=.73):
    voice = glide(effort(key, speed, length), end)
    t = np.arange(len(voice))/RATE
    buzz = np.sin(2*np.pi*(37*t + 1.8*np.sin(2*np.pi*3*t)))
    # Natural vocal underneath, with a rough, slower throat layer.
    lower = band(glide(voice, .48), 80, 930)
    return unit(fade(voice*(1+rasp*buzz) + lower*rasp, .004, .052))


def hiss(i, length):
    t = time(length)
    u = t/length
    # A narrowly focused sibilant opens out to a wide, breathy release.
    noise = rng.normal(size=len(t))
    bite = unit(band(noise, 4650-190*i, 8070-330*i))
    mouth = unit(band(noise, 2120+140*i, 3290+165*i))
    breath = unit(band(noise, 610, 2300))
    flow = [(1,.72,.48,.60),(.86,.43,.06,1),(1,.81,.94,.18),(.56,1,.66,.28)][i]
    air_flow = np.interp(u, [0,.07,.29,.45,.65,1], [0,*flow,0])
    flutter = .88+.12*np.sin(2*np.pi*((32-i*2)*t-8*t*t))
    return unit(fade(((1-u)*bite + (.34+.64*u)*mouth + .40*u*breath)
                     * air_flow * flutter, .005, .045))


def rattle(count, duration, freq, scatter=.26):
    """A decelerating cluster of soft, irregular scale / shell clicks."""
    layers = []
    for n in range(count):
        u = n/count
        life = rng.uniform(.017,.041)
        delay = duration*(.55*u+.45*u*u) + rng.uniform(0,.002)
        hz = freq*rng.uniform(1-scatter, 1+scatter)
        tap = mix((.48,0,body(hz, life,.69)), (.65,0,air(life, hz*.73, hz*1.9)))
        layers.append((rng.uniform(.52,1)*(1-.68*u), delay, tap))
    return unit(mix(*layers))


def stridulate(i, count, falling):
    # Overlapping saw-like teeth and short voiced sweeps, not a pure tone.
    layers = []
    delay = .0
    for n in range(count):
        u = n/count
        hz = (2100+160*i)*((1-.55*u) if falling else (.78+.56*u))
        dur = rng.uniform(.039,.075)
        t = time(dur)
        phase = 2*np.pi*hz*(t-.28*t*t/dur)
        rasp = np.sin(phase)+.35*np.sin(phase*1.91)+.22*np.sin(phase*3.1)
        tooth = fade(rasp*np.exp(-3.1*t/dur),.002,.008)
        layers.append(((.85-.48*u) if falling else .66,delay,
                       mix((.47,0,tooth),(.56,0,air(dur,1520,6440)))))
        delay += rng.uniform(.024,.043)*(1+u*.88)
    return unit(mix(*layers))


def drip(i, n, spread):
    layers = []
    for j in range(n):
        hz = rng.uniform(300,1100)*(1.12-.06*i)
        delay = rng.uniform(0,spread)
        layers.append((rng.uniform(.18,.57),delay,body(hz, .104, .44, .005, .028)))
    return unit(mix(*layers, (.42,0,air(spread+.1,380,1950,.02))))


def fracture(count, spread, pitch):
    """Dry snaps followed by smaller splinters and loose joints."""
    clicks = []
    for j in range(count):
        u = j/count
        at = spread*u**1.59
        freq = rng.uniform(810,1590)*pitch
        life = rng.uniform(.026,.066)
        tap = mix((.51,0,body(freq,life)),(.25,0,body(2.27*freq,life*.61)),
                  (.22,0,body(3.43*freq,life*.49)),(.95,0,air(.024,1300,10600)),
                  (.50,.002,air(.047,540,3830)))
        clicks.append((rng.uniform(.58,1)*(1-.64*u),at,tap))
    return unit(mix(*clicks))


def clatter(i, material, weight, count, spread, pitch):
    layers = []
    for j in range(count):
        u = j/count
        delay = spread*u**1.42 + rng.uniform(0,.012) if j else 0
        speed = pitch*rng.uniform(.77,1.22)
        strike = impact(material,weight,i+j,speed,.16+rng.random()*.14)
        layers.append(((1-.68*u)*rng.uniform(.72,1.0),delay,strike))
    return unit(mix(*layers))


def creature(family, i):
    # The fall is a separate cue timed to the physical landing. Keep the
    # death voice free of a second generic ground hit.
    pitch = [.95,1.07,.91,1.02][i]
    dust = sample("footstep_grass_%03d"%i, pitch, .23)
    leather = sample("cloth%d"%(i+1), pitch*.92, .28)
    punch = impact("Punch","medium",i, pitch*1.14, .21)
    soft = impact("Soft","heavy",i, pitch*.97, .32)
    fall = mix((.77,0,soft),(.58,.019,dust),(.36,0,body(89*pitch,.29,1.85)))
    flap = sample("bookFlip%d"%(1+i%3),pitch*1.18,.27)
    if family == "snake":
        scales = rattle(10+i,.24,3100)
        hurt = mix((.32,0,punch),(.95,.004,hiss(i,[.29,.43,.24,.34][i])),(.24,.018,scales))
        land = mix((.70,0,fall),(.55,.009,leather),(.41,.026,scales),(.29,.06,hiss(i,.22)))
        death = mix((.49,0,scales),(.94,.009,hiss(i,.58+.043*i)),
                    (.41,.05,air(.59,400,2430,.093)),
                    (.21,.28,rattle(7,.25,1760)))
    elif family == "insect":
        shell = impact("Wood","light",i,1.64*pitch,.13)
        hurt = mix((.41,0,shell),(.74,.009,stridulate(i,[4,6,3,5][i],i==2)),
                   (.34,.025,leather),(.31,.09,rattle(3+i,.147,2530)))
        land = mix((.72,0,fall),(.62,.006,shell),(.49,.037,rattle(6+i,.21,1830)))
        death = mix((.74,0,stridulate(i,9+i,True)),(.53,.04,shell),
                    (.36,.13,rattle(10,.27,3190)),(.35,.25,flap))
    elif family == "bone":
        # Hollow, brittle transients, with fragments bouncing after the break.
        chips = fracture(8+i,.164,pitch)
        crack = sample("footstep_snow_%03d"%i,1.79*pitch,.21)
        joint = impact("Wood","light",i,1.36*pitch,.11)
        hurt = mix((.68,0,crack),(.97,.004,chips),(.37,.001,joint),
                   (.62,.022,fracture(4,.083,.73*pitch)))
        land = mix((.62,0,fall),(.60,.016,joint),(.75,.041,fracture(8,.32,.80)))
        death = mix((.76,0,crack),(.80,.013,fracture(11+i,.53,.78)),
                    (.63,.125,chips),(.58,.184,fracture(6,.43,1.22)),(.43,.076,joint))
    elif family in ("orc","beast","dragon","mage"):
        return voiced(family,i,pitch,punch,leather,fall)
    elif family == "stone":
        grit = sample("impactMining_%03d"%i, .72*pitch, .39)
        chips = grains(22,.26,430,4800)
        hurt = mix((.82,0,grit),(.67,0,punch),(.47,.026,chips),(.32,0,body(144,.24,1.43)))
        land = mix(fall,(.63,0,grit),(.29,.003,body(64,.41,1.72)),(.48,.07,chips))
        death = mix((.75,0,grit),(.49,.018,air(.65,74,540)),
                    (.59,.049,clatter(i,"Plank","medium",6,.43,.65)),
                    (.35,.23,grains(35,.46,310,3800)))
    elif family == "metal":
        plate = impact("Plate","medium",i,pitch,.32)
        ring = impact("Metal","light",i,pitch*1.17,.29)
        hurt = mix((.71,0,plate),(.37,.006,ring),(.25,.014,punch))
        land = mix(fall,(.72,0,impact("Plate","heavy",i,pitch*.78,.35)),(.48,.072,ring))
        death = mix((.57,0,impact("Bell","heavy",i,.8*pitch,.59)),
                    (.78,.02,clatter(i,"Plate","light",5,.45,.86)),(.28,.29,ring))
    elif family == "wood":
        snap = impact("Plank","medium",i,pitch*1.12,.28)
        creak = sample("creak%d"%(i%3+1),1.25*pitch,.64)
        hurt = mix((.81,0,snap),(.45,.007,sample("chop",1.33*pitch,.24)),(.33,.03,dust))
        land = mix(fall,(.81,0,impact("Wood","heavy",i,.76*pitch,.38)),(.45,.063,snap))
        death = mix((.75,0,creak),(.51,.073,snap),(.67,.22,clatter(i,"Wood","medium",4,.29,.92)))
    elif family == "ghost":
        cry = glide(effort(["3yell7","3yell8","3yell11","3yell14"][i],1.29,.70),.38)
        breath = unit(band(cry,550,4500))
        shroud = air(.37,430,4800,.062)
        hurt = mix((.52,0,shroud),(.7,.018,fade(breath[:frames(.29)],.003,.09)))
        land = mix((.48,.027,fall),(.78,0,shroud),(.49,.023,flap))
        death = mix((.77,0,cry),(.39,.052,glide(breath,1.35)),(.22,.14,cry),
                    (.23,.18,air(.58,690,4700,.16)))
    elif family == "slime":
        wet = drip(i,11,.16)
        hurt = mix((.52,0,punch),(.56,.008,wet),(.44,.004,body(267*pitch,.15,.46)))
        land = mix((.87,0,fall),(.67,.023,drip(i,14,.25)),(.28,.019,body(145,.22,1.86)))
        death = mix((.64,0,wet),(.55,.049,air(.44,172,1400,.07)),
                    (.82,.104,drip(i,28,.38)),(.43,.11,body(102,.38,3,.04,.119)))
    elif family == "wing":
        # Lightweight membrane tears and a fluttering descent.
        cry = stridulate(i,2+i%2,True)
        # Round the needle-like peak of the page snap without hiding the cry.
        flap = .55*np.tanh(flap*3.1)
        hurt = mix((.80,0,flap),(.62,.018,cry),(.61,0,air(.25,730,5040,.028)))
        land = mix((.55,0,fall),(.78,0,flap),(.66,.079,leather),(.31,.1,dust))
        death = mix((.81,0,flap),(.33,.025,glide(cry,.51)),(.70,.114,leather),
                    (.66,.19,sample("clothBelt",pitch,.39)),(.51,.21,air(.43,415,3620,.041)))
    else:
        raise ValueError(family)
    return hurt, land, death


def voiced(family, i, pitch, punch, leather, fall):
    # Separate casts and vocal gestures, especially for the short pain cues.
    yelp, groan, speed, rasp = {
        "orc": (["1yell1","1yell6","1yell7","1yell9"],
                ["1yell5","1yell11","1yell12","1yell13"], .79,.32),
        "mage": (["3grunt3","3grunt2","3grunt5","3grunt1"],
                 ["yell6","yell7","yell12","yell13"],1.02,.08),
        "beast": (["3yell3","3yell4","1yell14","3grunt4"],
                  ["2yell7","2yell10","3yell5","1yell10"],.68,.64),
        "dragon": (["2yell1","1yell15","1yell16","3grunt6"],
                   ["2yell2","2yell9","2yell3","2yell11"],.56,.81)
    }[family]
    voice = throat(yelp[i],speed,.37,rasp)
    final = throat(groan[i],speed,.83,rasp,.52)
    if family in ("beast","dragon"):
        # A low formant and a turbulent exhale beneath the jaw sound.
        roar = unit(band(glide(final,.32),98,620))
        throat_air = air(.45,180,1850,.054)
        hurt = mix((.64,0,punch),(.80,.006,voice),(.42,.008,throat_air))
        land = mix((.93,0,fall),(.34,0,body(63*pitch,.38,1.92)),(.44,.033,leather))
        death = mix((.82,0,final),(.52,.028,roar),(.31,.06,air(.72,150,2100,.14)))
        if family == "dragon":
            hurt = mix(hurt,(.34,0,hiss(i,.33)))
            land = mix(land,(.60,0,sample("bookClose",.57*pitch,.41)),(.36,.037,rattle(9,.32,1580)))
            death = mix(death,(.37,.03,hiss(i,.7)),(.56,.09,glide(final,1.68)))
        return hurt, land, death
    buckle = impact("Plate","light",i,1.14*pitch,.24)
    if family=="orc":
        return (mix((.83,.009,voice),(.53,0,punch),(.24,.006,buckle)),
                mix(fall,(.42,.022,leather),(.35,.051,buckle)),
                mix((.97,0,final),(.25,.01,leather),(.26,.08,air(.45,172,1660,.034))))
    return (mix((.82,.006,voice),(.48,0,leather),(.29,.006,punch)),
            mix((.83,0,fall),(.71,.018,leather),(.28,.027,sample("bookPlace%d"%(1+i%3),pitch,.29))),
            mix((.91,0,final),(.23,.044,glide(final,1.32)),(.25,.12,air(.5,940,6160,.165))))


def render():
    table = {}
    for family in ("snake","insect","bone","orc","beast","stone","metal",
                   "wood","ghost","slime","wing","dragon","mage"):
        takes = [creature(family, i) for i in range(4)]
        reel = "creature_" + family
        index = table[reel] = {}
        tracks = []
        offset = 0
        for kind, variants in zip(("hurt","land","death"), zip(*takes)):
            slices = index["mob_"+family+"_"+kind] = []
            for variation in variants:
                clip = master(variation)
                slices.append([offset, len(clip)])
                tracks.append(clip)
                offset += len(clip)
        sf.write(dest / (reel+".wav"), np.concatenate(tracks), RATE, subtype="PCM_16")
    with open("data/creature-sound.json", "w", encoding="utf-8", newline="\n") as f:
        json.dump(table, f, separators=(",",":"))
        f.write("\n")


if __name__ == "__main__":
    render()
