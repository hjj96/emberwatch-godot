"""Rebuild Frontier tower Foley using the shipped PCM banks. Run from the repo root."""
import json
from functools import lru_cache
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100
DEST = Path("assets/frontier_audio")


def time(sec):
    return np.arange(round(sec * SR)) / SR


def unit(a):
    return a / max(1e-10, np.max(np.abs(a)))


def band(a, lo, hi):
    return signal.sosfilt(signal.butter(3, [lo, hi], btype="bandpass", fs=SR, output="sos"), a)


def mix(*layers):
    parts = [(gain, round(delay * SR), x) for gain, delay, x in
             (part if isinstance(part, tuple) else (1., 0, part) for part in layers)]
    out = np.zeros(max(start + len(x) for _, start, x in parts))
    for gain, start, x in parts:
        out[start:start + len(x)] += gain * x
    return out


@lru_cache(None)
def source_bank():
    bank = {}
    for table in ("frontier-sound", "creature-sound"):
        for reel, rows in json.loads(Path(f"data/{table}.json").read_text()).items():
            rate, audio = wavfile.read(DEST / (reel + ".wav"))
            assert rate == SR and audio.ndim == 1
            for key, takes in rows.items():
                bank[key] = [unit(audio[p:p+n].astype(float)) for p, n in takes]
    return bank


def sample(key, speed=1., take=0):
    takes = source_bank()[key]
    clip = takes[take % len(takes)]
    if speed == 1.:
        return clip.copy()
    return unit(signal.resample_poly(clip, 1000, round(speed * 1000)))


def master(x):
    """Match the existing bank's 100 ms loudness and transient ceiling."""
    if not np.all(np.isfinite(x)) or np.max(np.abs(x)) < 1e-5:
        raise ValueError("Invalid tower take")
    x = band(mix(x, (.055, .019, x), (.033, .037, x)), 40, 15900)
    x = x[:np.flatnonzero(abs(unit(x)) > .0007)[-1] + round(.014 * SR)]
    x[:32] *= np.linspace(0, 1, 32)
    x[-512:] *= np.linspace(1, 0, 512)
    power = np.cumsum(np.r_[0, x*x])
    n = min(round(.1 * SR), len(x))
    rms = np.sqrt((power[n:] - power[:-n]).max() / n)
    return np.int16(x * min(.50 / abs(x).max(), .103 / rms) * 32767)


def machinery(i, rng):
    def clip(name, speed=1.):
        return sample(name, speed * rng.uniform(.96, 1.04), i)

    def air(d, low, high, peak=.008):
        t = time(d)
        env = np.interp(t, [0, peak, max(peak, .22*d), d], [0, 1, .7, 0])
        return unit(band(rng.normal(size=len(t)), low, high) * env**1.8)

    def bend(d, freq, end, decay=4., rise=.002):
        t = time(d)
        phi = np.cumsum(np.geomspace(freq, end, len(t))) * 2*np.pi / SR
        env = np.minimum(t / rise, 1.) * np.exp(-decay * t/d)
        return unit(np.sin(phi * rng.uniform(.947, 1.052)) * env)

    # Dry mechanisms and their elemental detail share ONE mixer voice.
    # A volley can no longer drop the ice, poison or fire layer separately.
    out = {}
    for kind in ("ballista", "catapult", "cannon"):
        for rune in ("venom", "arcane", "storm", "flame", "frost"):
            delay = .063 if kind == "catapult" else .013
            out[kind + "_" + rune] = mix(clip(kind), (.84, delay, clip(rune)))
    for key, base, accent, offset in [
        ("mill", "flame", "stake", .045), ("fangs", "venom", "ballista", .013),
        ("titan", "catapult", "stake", .103), ("sling", "catapult", "mortar", .069),
        ("tar", "flame", "venom", .047), ("toxic_mortar", "mortar", "venom", .054),
        ("rift", "void", "cannon", .066), ("thunderbolt", "storm", "ballista", .01),
        ("surtr", "flame", "barrage", .114), ("cauldron", "venom", "catapult", .067),
        ("cluster", "mortar", "cannon", .062), ("runestone", "stake", "arcane", .059),
        ("blight", "venom", "swarm", .092), ("bifrost", "arcane", "storm", .11),
        ("green_arc", "storm", "venom", .024), ("spruce", "stake", "venom", .04),
        ("winter", "frost", "ballista", .011), ("glacier", "frost", "stake", .087),
        ("snowball", "frost", "cannon", .051)
    ]:
        out[key] = mix(clip(base), (.68, offset, clip(accent)))

    # Each barrel has a fast, separate attack. Even the shortest 60 ms
    # interval leaves the next transient clear of the previous muzzle crack.
    t = time(.13)
    latch = clip("barrage", 1.32)[:len(t)] * np.exp(-t*36)
    fire = mix((.82, 0, air(.097, 170, 6800)), (.76, 0, bend(.115, 241, 53)),
               (.47, .018, latch), (.35, .038, air(.052, 2600, 6900)))
    out.update(
        ratchet=mix(latch, (.51, .004, air(.14, 650, 5400)), (.54, .017, bend(.078, 386, 137))),
        rotary=fire,
        stormgun=mix(fire, (.69, 0, air(.067, 4400, 13000)), (.49, .006, bend(.086, 2150, 132))),
        dartgun=mix(latch, (.73, .01, air(.17, 1070, 6900)), (.53, .016, bend(.137, 312, 739))),
        round_hit=mix(air(.102, 120, 1730), (.65, .006, bend(.11, 150, 43)), (.4, .01, latch)),
    )
    # Resonant charge, snap and descending electrical tail.
    t = time(.39)
    buzz = np.sin(np.cumsum(175 + 780*np.minimum(1, t/.19))*2*np.pi/SR)
    coil = np.tanh(buzz * 2.7)*np.interp(t, [0, .04, .16, .21, .39], [0, .18, .48, .13, 0])
    out.update(
        coil=mix(coil, (.58, .003, air(.24, 3300, 9300, .15)), (.37, 0, latch)),
        discharge=mix(clip("storm", 1.18), (.74, .032, clip("spark_hit")),
                      (.5, .012, bend(.165, 1720, 83)), (.4, .035, air(.37, 49, 255))),
        steam=mix(air(.48, 1660, 9400, .023), (.4, 0, clip("ice_hit", 1.42))),
        shatter=mix(clip("ice_hit", .79), (.65, .026, clip("stone_hit", 1.13))),
        conduction=mix(clip("spark_hit"), (.7, .079, clip("spark_hit", .79))),
    )

    # The clock winds down. Leave room at the end for the pause in its ticks.
    tick = clip("mob_metal_land", 2.)
    tick = tick[:round(.059*SR)] * np.exp(-time(.059)*55)
    out.update(
        clock=mix(*[(1., delay, tick) for delay in (0., .082, .176)],
                  (.35, .018, air(.27, 1800, 7200, .12))),
        time_stop=mix(*[(.81, delay, tick) for delay in (0., .154, .4, .79)],
                      (.35, 0, bend(.68, 631, 74, 2.5, .09)), (.62, .79, clip("ice_hit", .7))),
        cyclone=mix(air(.64, 130, 914, .27), (.48, .034, air(.53, 950, 4100, .19))),
        tempest=mix(air(.89, 80, 505, .27), (.87, .04, clip("storm", .85)),
                    (.74, .37, clip("storm", 1.18))),
        flare=mix(clip("barrage"), (.43, .013, bend(.26, 776, 1990, 1.9, .045))),
        fireworks=mix(clip("mortar", 1.33), (.44, .016, bend(.43, 505, 2085, 1.6, .08))),
        crackle=mix(air(.19, 170, 4200), *[(rng.uniform(.24,.57), rng.uniform(.036,.34),
                                           air(.021, 2200, 12100)) for _ in range(13)]),
    )
    # A cork-like pop, the main blast and a tiny helmet bouncing back down.
    out.update(
        doomshell=mix(clip("mortar", .74), (.67, .08, clip("mob_metal_hurt", .95))),
        singularity=mix(clip("void", 1.07), (.42, 0, bend(.38, 99, 423, 2., .03))),
        suction=mix(air(.83, 80, 1280, .7), (.38, 0, bend(.82, 66, 597, .88, .6))),
        gravity=mix(air(.68, 45, 600, .56), (.48, 0, bend(.66, 361, 46, .52, .45))),
        implosion=mix(bend(.52, 124, 32), (.83, 0, air(.48, 48, 1040)),
                      (.49, .006, clip("magic_hit", .78))),
        doom_blast=mix((.31, 0, bend(.064, 366, 88)), (1., .069, clip("shell_hit", .77)),
                       (.93, .073, air(.99, 47, 300)), (.65, .089, air(.66, 186, 2580)),
                       (.57, .81, clip("mob_metal_land", 1.25)), (.25, .946, bend(.25, 1150, 1128))),
        meteor=mix(air(.59, 194, 1470, .47), (.39, 0, bend(.56, 890, 93, .94, .36))),
        rain=mix(*[(1., n*.36, air(.45, 124, 2130, .33)) for n in range(3)]),
        volcano=mix(air(1.13, 48, 340, .3), (.68, .01, clip("rock_break", .76)),
                    (.47, .21, clip("flame", .92))),
        lava=mix(clip("fire_hit", .85), (.77, .03, clip("stone_hit", .88))),
    )
    out.update(
        flyby=mix(air(.31, 310, 3840, .091), (.26, 0, bend(.30, 815, 230, 1.89, .089))),
        capacitor=mix(bend(.18, 852, 1010, 1.25, .026), (.47, 0, air(.19, 3560, 8500, .05))),
    )
    # Keep the familiar base weapons. Vary the cord slap, counterweight
    # and recoil of the carriage independently of the pitch at playback.
    out.update(
        ballista_plain=mix(clip("ballista"), (.35, .02, bend(.14, 378, 128)),
                           (.27, rng.uniform(.03, .06), air(.22, 800, 7000))),
        catapult_plain=mix(clip("catapult"), (.41, rng.uniform(.09, .16), clip("mob_wood_land", .89))),
        cannon_plain=mix(clip("cannon"), (.34, rng.uniform(.06, .12), clip("mob_metal_land", .92)),
                         (.29, .011, bend(.45, 98, 47))),
    )
    return out


def export():
    from tower_beasts import design as beasts
    from tower_myth import design as myth
    from tower_resonance import design as resonance
    table = {}
    # Stable seeds per group keep revisions to one family local to its reel.
    reels = [("mechanisms", machinery), ("beasts", beasts), ("myth", myth), ("resonance", resonance)]
    for index, (name, designer) in enumerate(reels):
        takes = [designer(i, np.random.default_rng(20260 + index*10 + i)) for i in range(3)]
        rows, audio, size = {}, [], 0
        for key in takes[0]:
            rows[key] = []
            for take in takes:
                x = master(take[key])
                rows[key].append([size, len(x)])
                audio.append(x)
                size += len(x)
        assert len({x.tobytes() for x in audio}) == len(audio)
        wavfile.write(DEST / f"tower_{name}.wav", SR, np.concatenate(audio))
        table["tower_" + name] = rows
        print(name, len(rows), "effects,", size, "frames")
    Path("data/tower-sound.json").write_text(json.dumps(table, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    export()
