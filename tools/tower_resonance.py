"""One-shots for disc and bell lineages. Rendered offline by tower_sound.py."""
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import resample_poly

from tower_myth import TAU, phase, wind, resonator, surf, valley, envelope
from tower_sound import SR, time, unit, mix, sample, band


def clang(rng, hz, duration, modes):
    """Strike the same material at a different point for each take."""
    t = time(duration)
    body = np.zeros_like(t)
    for partial, level in modes:
        w = TAU*hz*partial*rng.uniform(.997, 1.003)
        body += level*rng.uniform(.79, 1.1)*np.sin(w*t)*np.exp(-5*t*partial**.48/duration)
    return unit(body*(1-np.exp(-2300*t)))


def sweep(hz, seconds, rise=.002, fall=4.5):
    t = time(seconds)
    p = phase(np.interp(t/t[-1], np.linspace(0, 1, len(hz)), hz))
    return unit(np.sin(p)*np.minimum(1, t/rise)*np.exp(-fall*t/seconds))


def blade(rng, speed, duration):
    # Blade teeth chop the air. Buffeting slows as the blade loses spin.
    t = time(duration)
    pulse = phase(speed*(1.17-.67*t/duration))
    edge = unit(band(rng.normal(size=len(t)), 1090, 6420))
    air = unit(band(rng.normal(size=len(t)), 160, 1100))
    shape = np.sin(np.pi*t/duration)**.74
    return unit(shape*((.72+.28*np.cos(pulse))*air +
                       (.72+.28*np.cos(pulse*7))*edge + .21*np.sin(pulse*31)))


def whale(rng, pitch):
    # Long underwater call, then a short, close tail slap on impact.
    t = time(1.09)
    f = envelope(t, (0, 82), (.19, 170), (.32, 219), (.68, 166), (1, 84))
    p = phase(f*pitch*(1+.013*np.sin(29*t)))
    body = np.sin(p)+.54*np.sin(2*p+.6)+.27*np.sin(3*p)
    call = body*envelope(t, (0, 0), (.1, 1), (.59, .66), (.79, .29), (1, 0))
    opening = valley(rng, mix(call, (.82, 0, wind(rng, .49, 74, 975, .047)),
                              (.62, .096, surf(rng, 62, .65, 130))))
    rate, slap = wavfile.read(Path(__file__).parent / "foley/whale_tail.wav")
    assert rate == SR and slap.ndim == 1
    splash = unit(resample_poly(slap.astype(float), 100, round(92*pitch)))
    spray = np.tanh(5.2*splash)
    return opening, mix(spray, (.88, .01, sweep([209, 54, 41], .47)),
                        (.72, .03, wind(rng, .76, 50, 368, .034)),
                        (.48, .083, surf(rng, 91, .61, 425)))


def design(i, rng):
    pitch = [.983, 1.039, .932][i]

    def clip(name, speed=1.):
        return sample(name, speed*pitch, i)

    def air(*args):
        return wind(rng, *args)

    def ring(hz, life):
        return resonator(rng, hz*pitch, life)

    def bell(hz, life):
        return clang(rng, hz*pitch, life, [
            (.51, .43), (1, .95), (1.009, .26), (1.22, .61), (1.50, .4),
            (2.04, .94), (2.71, .47), (3.4, .52), (4.11, .26), (5.36, .44)])

    def string(hz, life):
        return clang(rng, hz*pitch, life, [
            (1, .81), (2.003, .63), (3.006, .47), (4.018, .14), (5.041, .36), (7.07, .16)])

    def swipe(speed, duration):
        return blade(rng, speed*pitch, duration)

    def drum(hz, life):
        return mix(sweep(np.array([2.35, 1.04, .97, .86, .8])*hz*pitch, life),
                   (.49, 0, clang(rng, hz*1.6*pitch, life*.6,
                                  [(1, 1.), (1.57, .6), (2.17, .41), (3.81, .39)])),
                   (.76, 0, air(.136, 204, 3640)), (.44, .012, clip("mob_wood_land", 1.65)))

    def debris(amount, duration, hz):
        return unit(mix(*[(rng.uniform(.24, .81), duration*u*u, ring(hz*rng.uniform(.7, 2.), .13))
                          for u in rng.random(amount)]))

    def pair(name, release, hit):
        bank[name] = release
        bank[name+"_hit"] = hit

    bank = {}
    # Cutting weapons. The rewind is a separate cue, timed by the simulation.
    pair("disc", mix(swipe(27, .38), (.61, 0, clip("mob_metal_land", 1.41)), (.43, .012, ring(797, .25))),
         mix(clip("bolt_hit", 1.14), (.73, 0, air(.14, 930, 6740)), (.36, 0, ring(641, .17))))
    pair("harpoon", mix(clip("ballista", .83), (.66, .035, debris(6, .18, 974))),
         mix(clip("stake", 1.04), (.65, .006, sweep([840, 267, 126], .19))))
    bank["rewind"] = mix(air(.31, 680, 4860, .163), (.46, .01, sweep([239, 511, 1393], .22, .13, 1.3)),
                         (.67, .186, clip("mob_metal_land", 1.35)))
    pair("millstone", mix(clip("catapult", 1.17), (.89, .04, clip("mob_stone_hurt", .74))),
         mix(clip("stone_hit", .93), (.77, 0, air(.28, 64, 446)), (.58, .02, swipe(8, .26))))
    pair("spike_mine", mix(clip("mortar", 1.36), (.51, .03, ring(329, .26))),
         mix(clip("mob_metal_hurt", 1.4), (.67, 0, air(.127, 450, 5100))))
    bank["mine_burst"] = mix(clip("shell_hit", .84), (.57, .02, debris(12, .23, 1480)))
    pair("flytrap", mix(clip("mob_wood_hurt", 1.24), (.72, .056, clip("venom", .89))),
         mix(clip("mob_bone_hurt", 1.5), (.7, .031, surf(rng, 28, .17, 308))))
    pair("moonblade", mix(swipe(9, .52), (.43, .006, bell(702, .52)), (.59, .017, clip("arcane", 1.47))),
         mix(clip("magic_hit", 1.35), (.54, 0, ring(955, .23))))
    pair("crucible", mix(clip("flame", .76), (.81, .066, surf(rng, 57, .42, 114))),
         mix(air(.32, 2510, 9300, .012), (.96, 0, clip("rock_break", 1.38))))
    pair("magnet", mix(sweep([128, 365, 436, 833], .34, .21, 1.97),
                       (.54, 0, clip("storm", 1.37)), (.72, .07, debris(13, .23, 930))),
         mix(clip("spark_hit", 1.24), (.67, .01, debris(9, .128, 1320))))
    pair("ice_star", mix(clip("frost", 1.22), (.92, .014, swipe(36, .29))),
         mix(air(.17, 1150, 8100), (.9, .004, clip("ice_hit", 1.26))))
    pair("twin_saws", mix(swipe(39, .34), (.92, .089, swipe(32, .32)), (.53, 0, clip("barrage", 1.17))),
         mix(swipe(69, .152), (.73, .013, clip("mob_metal_hurt", .89)),
             (.47, .061, clip("bolt_hit", 1.57))))

    # Brass, stretched hide and plucked strings. Separate the sound at the
    # instrument from the pressure transient at each victim.
    pair("war_bell", mix(bell(342, .88), (.32, 0, clip("mob_wood_land", 1.46))),
         mix(air(.18, 118, 1300), (.51, 0, ring(296, .23))))
    pair("gong", mix(ring(136, 1.21), (.53, 0, bell(227, .96)), (.79, .03, air(.82, 270, 2550, .18))),
         mix(air(.29, 85, 670), (.56, .01, ring(159, .31))))
    pair("lyre", mix(string(268, .64), (.59, .003, clip("bow", 1.11))),
         mix(swipe(14, .16), (.56, .009, string(509, .27))))
    pair("war_drum", drum(105, .52), mix(drum(79, .31), (.71, 0, clip("land", 1.31))))
    # A breathy cluster of pipes with six powder snaps.
    pipes = [(1., j*.032, string(137+17*j, .38)) for j in range(6)]
    shots = [(.82, j*.032, air(.084, 208, 2980)) for j in range(6)]
    pair("organ", mix(*pipes, *shots, (.94, .036, clip("cannon", 1.22))),
         mix(clip("shell_hit", 1.33), (.6, 0, sweep([318, 95, 55], .17))))
    pair("spores", mix(surf(rng, 30, .39, 370), (.71, 0, air(.45, 998, 4000, .105))),
         mix(clip("acid_hit", 1.31), (.55, 0, sweep([376, 1320, 145], .091))))
    pair("souls", mix(clip("mob_ghost_hurt", .93), (.57, 0, clip("mob_bone_land", .89)),
                      (.75, .052, air(.41, 640, 4170, .17))),
         mix(clip("magic_hit", .91), (.64, 0, clip("mob_bone_hurt", 1.39))))
    pair("brazier", mix(clip("flame", 1.11), (.52, 0, ring(221, .45)), (.39, .071, clip("ember_pop", 1.51))),
         mix(clip("fire_hit", 1.19), (.52, .026, air(.23, 1950, 7250))))
    pair("tuning_fork", mix(clang(rng, 559*pitch, .76, [(1., .69), (1.018, .51), (2.01, .22)]),
                            (.57, 0, clip("spark_hit", 1.19))),
         mix(clip("storm", 1.43), (.49, .006, sweep([1376, 136, 711], .13))))
    pair("ice_chimes", mix(*[(.57, j*.046, ring(f, .47)) for j, f in enumerate([894, 1314, 782, 1563])],
                           (.72, .012, air(.39, 2060, 6760, .116))),
         mix(ring(1460, .195), (.86, 0, clip("ice_hit", 1.48))))
    pair("belfry", mix(bell(517, .95), (.6, .021, clip("mob_metal_hurt", 1.33))),
         mix(bell(194, .96), (.68, 0, air(.45, 83, 570)), (.43, .008, drum(77, .31))))

    # Second and third fusions. Related timbres link each pair to its parent.
    chain = debris(15, .235, 622)
    pair("storm_anchor", mix(chain, (.83, .029, clip("storm", .76)), (.72, .008, clip("mob_metal_land", .78))),
         mix(clip("spark_hit", .91), (.58, 0, ring(284, .33)), (.71, .013, air(.29, 66, 474))))
    pair("thorn_eye", mix(clip("arcane", .91), (.85, .042, clip("tree_fall", 1.67))),
         mix(clip("mob_wood_death", 1.53), (.65, 0, clip("acid_hit", 1.12))))
    pair("starbow", mix(*[(1., j*.056, clip("bow", 1.22+j*.14)) for j in range(3)],
                        (.6, .089, bell(951, .59))),
         mix(ring(601, .42), (.77, 0, clip("sun", 1.35))))
    pair("iron_comet", mix(clip("cannon", .93), (.53, .016, sweep([625, 1562, 185], .396, .025, 2.4)),
                           (.82, .02, swipe(17, .41))),
         mix(clip("mob_metal_land", .81), (.83, 0, clip("bolt_hit", .94)), (.48, 0, debris(6, .1, 1167))))
    pair("berserker", mix(drum(77, .69), (.74, .022, clip("flame", .81))),
         mix(drum(121, .33), (.84, 0, clip("fire_hit", 1.26))))
    pair("dead_king", mix(clip("mob_ghost_death", 1.11), (.89, .026, clip("frost", .86)),
                          (.82, .085, swipe(7, .316))),
         mix(clip("ice_hit", .889), (.71, .011, clip("mob_bone_death", 1.38))))
    pair("swan_harp", mix(string(207, .92), (.69, .028, string(313, .84)),
                          (.72, .003, clip("mob_wing_land", 1.12))),
         mix(string(426, .38), (.7, 0, air(.22, 1260, 4900)), (.51, .013, string(629, .29))))
    call, splash = whale(rng, pitch)
    pair("tide_whale", mix(call, (.46, 0, chain)), mix(splash, (.62, .106, clip("storm", 1.18))))
    cry = sweep(np.array([842, 1383, 1047, 574])*pitch, .62, .049, 2.44)
    pair("phoenix", valley(rng, mix(cry, (.9, 0, clip("mob_wing_hurt", .79)),
                                   (.88, .026, clip("flame", .86)), (.55, .013, string(347, .66)))),
         mix(clip("fire_hit", .99), (.72, .003, swipe(13, .27))))
    bank["rebirth"] = mix(air(.75, 58, 579), (.91, .02, clip("flame", .71)),
                          (.82, .014, clip("shell_hit", .84)), (.36, .124, bell(543, .63)))
    return bank
