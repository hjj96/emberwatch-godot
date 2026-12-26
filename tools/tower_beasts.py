"""Animal and spell articulations for Frontier's tower sound bank."""
import numpy as np
from tower_sound import SR, time, unit, mix, sample, band

TAU = np.pi * 2


def curve(t, values):
    return np.interp(t, np.linspace(0, t[-1], len(values)), values)


def formants(src, peaks):
    return unit(sum(gain * unit(band(src, lo, hi)) for lo, hi, gain in peaks))


def throat(rng, hz, roughness):
    # Pitch instability across pulses and the noise leaking between them.
    noise = rng.normal(size=len(hz))
    flutter = unit(band(noise, 12, 125))
    cycles = np.cumsum(hz * (1 + roughness * flutter)) / SR
    pulse = np.exp(5 * (np.cos(TAU * cycles) - 1))
    return pulse - .18 + roughness * (.35 + pulse) * noise


def bleat(i, rng):
    t = time([.56, .47, .61][i])
    # Lips open from a nasal consonant to a tremulous, falling vowel.
    vibrato = np.sin(TAU * ((10.7 + i) * t - 3.8 * t*t))
    hz = curve(t, [160, 310, 340, 325, 316, 290, 252, 144]) * [1, 1.16, .91][i]
    src = throat(rng, hz * (1 + .071 * vibrato), .095)
    mouth = curve(t, [0, 1, 1, 1, 1, .95, .75, .2])
    nasal = formants(src, [(235, 410, 1), (870, 1240, .38)])
    vowel = formants(src, [(260, 440, .51), (640, 965, 1), (1350, 1630, .76),
                           (2210, 2880, .48), (3200, 4350, .26)])
    env = curve(t, [0, 1, .92, 1, .88, .91, .8, .53, 0])
    voice = ((1-mouth)*nasal + mouth*vowel) * env * (.8+.2*vibrato)
    return mix(voice, (.14, .018, sample("mob_slime_hurt", 1.41, i)))


def corvid(i, rng):
    t = time([.38, .32, .43][i])
    hz = curve(t, [375, 586, 545, 482, 422, 344, 199]) * [1., 1.09, .89][i]
    # Two sides of the syrinx vibrate at different rates during the caw.
    rasp = throat(rng, hz, .29) + .62 * throat(rng, hz*.53, .34)
    call = formants(rasp, [(420, 770, .53), (860, 1430, 1), (1690, 2310, .65),
                           (2620, 3480, .4), (4400, 5750, .17)])
    return call * curve(t, [0, 1, 1, .94, .72, .35, 0]) * (.8+.2*np.sin(TAU*48*t))


def wingbeats(i, rng):
    strokes = []
    for j in range(3):
        t = time(.18)
        feathers = formants(rng.normal(size=len(t)), [(90, 350, 1), (570, 1620, .87),
                                                     (2600, 5080, .4)])
        at = j * [.115, .105, .13][i]
        strokes.append((1-.18*j, at, feathers * curve(t, [0, .83, 1, .24, .38, .1, 0])))
        strokes.append((.4-.09*j, at+.009, sample("mob_wing_land", 1.36+.2*j, (i+j)%4)))
    return unit(mix(*strokes))


def beetles(i, rng):
    swarm = []
    for j in range(6):
        t = time(rng.uniform(.31, .49))
        wing = rng.uniform(138, 248) * curve(t, [.62, 1.19, 1, .85, .7])
        phase = TAU*np.cumsum(wing * (1+.045*np.sin(TAU*(15+j)*t))) / SR
        hum = np.sin(phase) + .67*np.sin(phase*3) + .32*np.sin(phase*7)
        swarm.append((.21, rng.uniform(.02, .13), hum * np.sin(np.pi*t/t[-1])))
    return mix((.83, 0, sample("mob_slime_hurt", 1.32, i)),
               (.56, .014, sample("mob_insect_hurt", 1.23, i)), *swarm)


def snakes(i, rng):
    t = time(.71)
    noise = rng.normal(size=len(t))
    hiss = formants(noise, [(1480, 2550, .71), (4170, 6300, 1)])
    body = formants(noise, [(85, 440, 1), (640, 900, .68), (1210, 1520, .5)])
    undulation = .83+.17*np.sin(TAU*(32*t-13*t*t))
    hiss = hiss * curve(t, [0, 1, .78, .3, .61, .38, 0]) * undulation
    coil = body * curve(t, [0, .61, 1, .94, .72, .36, 0]) * undulation
    viper = mix(*[(.83-j*.16, j*(.088+.013*i), sample("mob_snake_hurt", 1+j*.21, (i+j)%4))
                  for j in range(3)])
    serpent = mix(coil, (.68, .01, hiss), (.51, 0, sample("mob_snake_death", .81, i)))
    # A brief contraction leads into the double snap of the jaws.
    bite = mix((.55, 0, sample("mob_snake_land", 1.62, i)),
               (.86, .064, sample("mob_bone_hurt", .89, i)),
               (.53, .087, sample("mob_slime_land", .96, i)))
    return {"viper": viper, "serpent": serpent, "bite": bite}


def whisper(i, rng):
    t = time(.48+.043*i)
    air = rng.normal(size=len(t))
    open_vowel = formants(air, [(540, 780, 1), (1380, 1660, .95), (2970, 3550, .58)])
    closed = formants(air, [(320, 520, .74), (2060, 2500, 1), (5010, 6430, .55)])
    mouth = curve(t, [.01, .75, .97, .04, .11, .65, .25, .02])
    whisp = (open_vowel*mouth + closed*(1-mouth)) * curve(t, [0, 1, .67, .13, .86, .55, 0])
    return mix(whisp, (.3, .075, whisp[::-1]), (.34, .018, sample("arcane", 1.31, i%2)))


def fire(i, rng):
    t = time([.99, 1.04, .94][i])
    plume = formants(rng.normal(size=len(t)), [(58, 192, 1), (234, 840, .72),
                                              (970, 2380, .36), (3100, 5900, .17)])
    surge = curve(t, [0, 1, .85, .92, .85, .78, .88, .65, .54, .38, 0])
    breath = mix(plume * surge, (.53, 0, sample("flame", .87, i%2)),
                 *[(.19, n*.21, sample("ember_pop", 1.46, (n+i)%3)) for n in range(4)])
    t = time(.56)
    voice = throat(rng, curve(t, [46, 96, 123, 106, 52, 39]), .44)
    growl = formants(voice, [(80, 182, 1), (295, 418, .73), (685, 995, .48)])
    roar = mix((.74, 0, sample("mob_dragon_hurt", .87, i)),
               (.67, .01, growl * curve(t, [0, 1, .88, .63, .49, 0])))
    inhale = sample("flame", 1.95, i%2)[::-1]
    hydra = mix((.46, 0, breath), (.82, 0, roar),
                (.73, .134, sample("mob_beast_hurt", 1.05, i)),
                (.68, .255, sample("mob_dragon_hurt", .71, (i+1)%4)))
    return {"dragon": mix((.51, 0, inhale), (.92, .087, roar)),
            "breath": breath, "hydra": hydra}


def design(i, rng):
    wings = wingbeats(i, rng)
    return {"raven": mix((.58, 0, wings), (1, .028, corvid(i, rng))),
            "wings": wings, "hive": beetles(i, rng), **snakes(i, rng),
            "sheep": bleat(i, rng), "seer": whisper(i, rng), **fire(i, rng)}
