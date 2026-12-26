"""One-shots for Frontier's mythic weapons, rendered by tower_sound.py.

All resonances and breath/noise layers are generated offline. The short
material transients are cut from the existing effects and creature reels.
"""
import numpy as np
from scipy.signal import fftconvolve

from tower_sound import SR, time, unit, mix, sample, band

TAU = 2*np.pi


def phase(hz):
    return TAU/SR*np.cumsum(hz)


def envelope(t, *points):
    return np.interp(t/t[-1], *zip(*points))


def wind(rng, duration, low, high, peak=0.):
    t = time(duration)
    puff = band(rng.normal(size=len(t)), low, high)
    contour = np.where(t < peak, (t/max(peak, .001))**2,
                       np.exp(-5*(t-peak)/(duration-peak)))
    return unit(puff*contour)


def resonator(rng, freq, duration):
    # Detuned inharmonic modes of a struck plate, highest partials die first.
    t = time(duration)
    y = np.zeros_like(t)
    for partial, level in [(1., 1.), (1.017, .37), (2.43, .46), (3.77, .23), (5.14, .16)]:
        w = TAU*freq*partial*rng.uniform(.986, 1.014)
        y += level*np.sin(w*t)*np.exp(-5*t*np.sqrt(partial)/duration)
    return unit(y*(1-np.exp(-1700*t)))


def valley(rng, call):
    # Diffuse return off the valley walls. Keep a clean transient for panning.
    impulse = wind(rng, .40, 100, 2300, .012)
    tail = unit(fftconvolve(call, impulse))[:len(call)+round(.065*SR)]
    tail[-round(.068*SR):] *= np.linspace(1., 0., round(.068*SR))
    return mix(call, (.19, .053, tail))


def horn(rng, pitch):
    # Air rush, sputter as the lip seals, then a single sustained pressure
    # pulse through the horn. The bell favours the middle harmonics.
    t = time(rng.uniform(.92, 1.04))
    pressure = envelope(t, (0, 0), (.04, .13), (.11, .83), (.21, 1),
                        (.44, .96), (.57, .85), (.71, .49), (1, 0))
    air = rng.normal(size=len(t))
    wobble = unit(band(air, 4, 17))
    fundamental = 95*pitch*(.92+.08*pressure+.012*wobble+.014*np.sin(23*t))
    lip = phase(fundamental)+.028*air
    buzz = np.zeros_like(t)
    for n, weight in enumerate([.76, 1., .48, .59, .25, .31, .2, .15, .12, .09, .07], 1):
        brightness = 1 if n < 4 else pressure
        buzz += weight*brightness*np.sin(n*lip+.28*n**1.8)
    bright = unit(band(buzz, 220, 1470))
    tone = pressure*(.75*unit(buzz)+.6*bright+.15*unit(band(air, 240, 1560)))
    blast = mix(tone, (.28, 0, wind(rng, .24, 415, 2100, .036)),
                (.12, .061, tone), (.08, .117, tone))
    return valley(rng, blast)


def howl(rng, pitch):
    # A bent vowel. The jaw opens on the upward scoop, the mouth rounds
    # and filters the upper partials out as the cry falls away.
    t = time(rng.uniform(.94, 1.12))
    air = rng.normal(size=len(t))
    pitch_curve = envelope(t, (0, 155), (.076, 254), (.18, 409), (.24, 428),
                          (.35, 414), (.53, 400), (.78, 333), (1, 205))
    jaw = envelope(t, (0, .3), (.12, 1), (.31, .32), (.65, .21), (1, .14))
    level = envelope(t, (0, 0), (.093, .63), (.18, 1), (.37, .82), (.58, .69), (1, 0))
    f = pitch_curve*pitch+unit(band(air, 3, 21))*8+np.sin(t*TAU*5.2)*4
    p = phase(f)+.043*unit(band(air, 30, 850))
    call = np.sin(p)+jaw*(.96*np.sin(2*p)+.5*np.sin(3*p)+.28*np.sin(4*p))
    call += .18*unit(band(air, 325, 1170))+.12*np.sin(p*.498)
    call = unit(call*level)
    growl = unit(band(sample("mob_beast_hurt", .83*pitch), 110, 1500))
    return valley(rng, mix(call, (.41, 0, growl), (.33, 0, wind(rng, .33, 141, 720, .046))))


def surf(rng, count, duration, base):
    # Gas pockets bursting at the surface chirp up as they shrink.
    jets = []
    for _ in range(count):
        u = rng.random()
        t = time(rng.uniform(.024, .093))
        f = base*2**rng.uniform(0., 2.7)
        bubble = np.sin(phase(f*(.82+.53*t/t[-1])))*np.exp(-5*t/t[-1])
        jets.append(((1-.68*u)*rng.uniform(.24, .81), duration*u**1.6, bubble))
    return unit(mix(*jets, (.72, 0, wind(rng, duration, 410, 4370, .03))))


def design(i, rng):
    pitch = [.983, 1.043, .931][i]

    def clip(name, speed=1.):
        return sample(name, speed*pitch, i)

    def air(*args):
        return wind(rng, *args)

    def ring(freq, life):
        return resonator(rng, freq*pitch, life)

    # A travelling split, then a spray of progressively lighter fragments.
    cracks = [(1-u*.73, .37*u**1.5, clip("mob_stone_hurt", .59+u))
              for u in np.sort(rng.random(7))]
    fissure = mix(clip("mob_bone_hurt", .74), (.9, .022, air(.68, 61, 330, .021)),
                  (.68, .067, clip("collapse_stone", .97)), *cracks)
    kraken = mix(clip("mob_dragon_hurt", .69), (.87, .04, surf(rng, 88, .54, 152)),
                 (.75, .005, air(.71, 54, 302, .12)), (.43, .176, air(.44, 514, 2930, .116)))
    tentacle = mix(air(.08, 1710, 8860, .022), (.91, .017, clip("mob_slime_land", .84)),
                   (.73, .029, surf(rng, 110, .47, 489)), (.86, .019, air(.44, 90, 820)),
                   (.52, .064, air(.44, 2200, 7760, .056)))

    # Fenrir swallows the light; Odin's smaller beam pulses much faster.
    eclipse = mix(air(.73, 71, 714), (.37, .05, clip("sun", .72)),
                  (.45, 0, air(.27, 530, 8190)), (.44, .019, clip("shell_hit", .79)))
    pages = [(1-u*.67, u*.15, clip("mob_wing_land", 1.23+u)) for u in (0., .51, .84)]
    odin = mix(*pages, (.63, .102, ring(885, .54)), (.25, .126, ring(1508, .37)),
               (.59, .012, air(.38, 430, 4330, .125)))
    t = time(.34)
    beam = np.sin(phase(1420*pitch*(.48+.52*np.exp(-17*t))))*np.exp(-13*t)
    sunbeam = mix(air(.32, 262, 2700, .012), (.34, .006, beam),
                  (.23, 0, ring(1220, .34)), (.31, .018, air(.21, 2560, 9400)))

    # Doppler whistle and rhythmic buffeting from the tumbling hammer.
    t = time(.51)
    gust = unit(band(rng.normal(size=len(t)), 215, 2900))
    spin = .63+.37*np.cos(TAU*(7*t+6*t*t))
    whistle = np.sin(phase(pitch*(1050-1380*t)))
    throw = (gust+.19*whistle)*spin*np.sin(np.pi*t/t[-1])**.8
    hammer = mix(throw, (.51, 0, clip("mob_metal_hurt", .78)))
    thunder = mix(ring(632, .56), (.83, 0, clip("mob_metal_land", 1.14)),
                  (.71, .017, clip("storm", .76)), (.77, .111, clip("cannon", .83)),
                  (1.3, .021, air(.67, 55, 347)), (.6, .055, air(.59, 251, 2530)),
                  (.68, .145, air(.52, 48, 177, .038)))
    iron = [(rng.uniform(.15, .37), rng.uniform(.03, .17), ring(rng.uniform(820, 2150), .3))
            for _ in range(7)]
    catch = mix(clip("mob_metal_death", 1.29), *iron)

    hull = mix((.48, 0, clip("mob_wood_death", .72)), clip("collapse_wood", .94),
               (.67, .016, air(.51, 88, 590, .072)),
               (.64, .135, clip("ice_hit", .88)), (.36, .31, clip("ice_hit", 1.15)))
    broadside = mix(clip("cannon", .93), (.77, .105, clip("cannon", 1.16)),
                    (.88, .145, clip("cannon", .78)), (.44, .17, air(.66, 75, 324)))
    return {
        "horn": horn(rng, pitch), "fissure": fissure, "kraken": kraken, "tentacle": tentacle,
        "wolf": howl(rng, pitch), "eclipse": eclipse, "odin": odin, "sunbeam": sunbeam,
        "hammer": hammer, "thunder_strike": thunder, "hammer_return": catch,
        "longship": hull, "broadside": broadside,
    }
