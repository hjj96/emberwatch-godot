"""Resonance family. Local +Y up, +Z front. Distances in meters."""
from math import cos, pi, sin, tau

import numpy as np

from .kit import ball, beam, box, joint, plate, ring, rod, transform


def V(x=0, y=0, z=0):
    return np.array([x, y, z], dtype=float)


gold = 'ffaa30'
brass = 'cf6920'
sun = 'ffe385'
navy = '172a48'
iron = '314966'
steel = '6386ab'
red = 'd42620'
darkred = '8e171e'
wood = '96512a'
grain = 'bc682c'
bone = 'fff2c4'
blue = '2075be'
violet = '8632e7'
ink = '130f24'


def build(i):
    {67:bell_head, 78:lyre, 79:drum, 80:pipes, 81:spores, 82:death,
     83:
         brazier, 84:
             fork, 85:
                 chimes, 86:
                     chapel}[i]()


def lathe(rows, n=12):
    for (y, r, _), (h, t, c) in zip(rows, rows[1:]):
        rod((0, y, 0), (0, h, 0), r, c, n, t)


def rivet(x, y, z, r=.062, c=gold):
    rod((x, y, z-.025), (x, y, z+.035), r, c, 8, r*.88)


def gem(x, y, z, s, c):
    ball((x, y, z), (s, .15*s/.1, s), c, 5, 2)


def bell(solo=False):
    lathe([(0, .615, ''), (.07, .615, brass), (.11, .625, sun), (.17, .53, gold),
           (.25, .46, brass), (.57, .40, gold), (.605, .42, brass), (.64, .42, sun),
           (.76, .375, gold), (.87, .234, gold), (.90, .145, sun), (.985, .125, navy)])
    # Tongue at the limit of its swing
    rod((0, .03, .21), (.075, -.15, .49), .058, navy, 8)
    ball((.075, -.15, .49), (.137, .155, .137), red, 8, 4)
    for j in range(6):
        with transform(rot=(0, 60*j+10, 0)):
            box((0, .416, .427), (.165, .165, .037), brass, (0, 0, 45))
            box((0, .416, .449), (.115, .115, .038), darkred if solo else navy, (0, 0, 45))
            if solo:
                rivet(0, .416, .46, .033, '*fff3ab')


def bell_head():
    with transform(rot=(0, 12, 0)):
        box((0, .083, 0), (1.76, .18, .51), wood, bevel=.035)
        for s in (-1, 1):
            box((s*.78, .745, 0), (.18, 1.42, .235), grain, bevel=.02)
            for h in (.18, 1.1):
                box((s*.78, h, 0), (.215, .15, .28), iron)
                rivet(.78*s, h, .15, .047)
            beam((s*.773, .1, .435), (s*.773, .69, 0), .128, wood)
            beam((s*.773, .1, -.435), (s*.773, .69, 0), .128, wood)
            box((s*.77, .077, 0), (.242, .155, .98), navy, bevel=.02)
        box((0, 1.386, 0), (2.015, .204, .269), wood, bevel=.022)
        for x in (-.936, .936):
            box((x, 1.386, 0), (.142, .241, .301), iron, bevel=.02)
            rivet(x, 1.386, .15)
        box((0, 1.386, 0), (.325, .236, .315), red, bevel=.025)
        rivet(0, 1.386, .17, .086)
        with joint('Bell'):
            with transform((0, .353, 0)):
                bell(True)


def lyre():
    with transform(rot=(-7, 12, 0)):
        # Curled arms clasp the upper bar and taper to points
        body = [(-.36, 0), (.36, 0), (.58, .235), (.50, .37), (0, .295), (-.50, .37), (-.58, .235)]
        plate(body, 0, .53, wood)
        box((0, .06, 0), (.84, .136, .535), navy, bevel=.03)
        rivet(0, .188, .29, .145, brass)
        rivet(0, .188, .32, .11, gold)
        rivet(0, .188, .355, .073, '*44fcf3')
        for s in (-1, 1):
            with transform(scale=(s, 1, 1)):
                shape = [(.31, .075), (.69, .24), (.89, .64), (.885, .955), (.753, 1.245), (.94, 1.535), (.60, 1.398), (.51, 1.228), (.665, .91), (.675, .68), (.501, .389), (.31, .31)]
                plate(shape, 0, .26, gold)
                plate([(.458, .177), (.627, .273), (.831, .66), (.822, .93), (.641, 1.248), (.723, .91), (.727, .66)], .139, .041, blue)
                plate([(.52, 1.23), (.62, 1.438), (.951, 1.59), (.74, 1.237)], 0, .277, sun)
                rivet(.72, 1.238, .155, .105, navy)
                rivet(.72, 1.238, .19, .072, red)
        box((0, 1.239, 0), (1.38, .111, .145), wood)
        for j in range(-2, 3):
            x = .185*j
            with joint('Strings'):
                rod((x*.55, .26, 0), (x, 1.237, 0), .022, '*fff3b3', 6)
            rod((x, 1.201, 0), (x, 1.334, 0), .044, gold, 6)
        for h, c in [(.278, brass), (.319, gold)]:
            box((0, h, .04), (.866, .052, .23), c)


def drum():
    # Three-quarter tilt exposes both the hide and the rope tensioners.
    lathe([(-.03, .30, ''), (.15, .43, iron), (.22, .472, gold), (.49, .39, navy)], 10)
    with transform((0, .66, 0), rot=(23, 16, 0)):
        lathe([(-.41, .655, ''), (-.35, .72, brass), (-.255, .72, gold),
               (-.226, .665, navy), (.226, .665, red), (.255, .705, navy), (.335, .72, gold),
               (.395, .66, brass), (.405, .65, bone)], 12)
        for j in range(12):
            with transform(rot=(0, j*30, 0)):
                rim = V(0, -.268, .682)
                for s in (-1, 1):
                    rod(rim, V(s*.18, .267, .666), .023, sun, 5)
                ball(rim, .055, navy, 6, 3)
        ring((0, .411, 0), .43, .024, red, (0, 1, 0), 12, 5)
        for j in range(4):
            with transform(rot=(0, j*90, 0)):
                box((0, .415, .194), (.124, .016, .274), red)
                box((0, .416, .299), (.155, .016, .155), red, (0, 45, 0))
        for s in (-1, 1):
            a = V(.968*s, .862, -.18)
            b = V(.256*s, .55, .12)
            with joint('Stick' if s < 0 else 'Twin'):
                rod(a, b, .054, wood, 8, .042)
                rod(a, a+(b-a)*.16, .065, navy, 8)
                rod(a+(b-a)*.16, a+(b-a)*.24, .066, gold, 8)
                ball(b, .133, navy, 8, 4)
                ring(b, .121, .023, gold, b-a, 8, 4)


def pipes():
    with transform(rot=(0, 15, 0)):
        box((0, .206, 0), (1.92, .378, .65), wood, bevel=.045)
        box((0, .067, 0), (1.98, .134, .67), navy, bevel=.035)
        box((0, .373, 0), (1.953, .093, .691), gold, bevel=.024)
        with joint('Pipes'):
            for j in range(-3, 4):
                h = .924+abs(j)*.214
                with transform((j*.26, 0, -.078)):
                    lathe([(.40, .096, ''), (.49, .123, steel), (.55, .123, gold),
                           (h-.172, .123, iron), (h-.104, .143, steel), (h-.036, .144, brass), (h, .144, gold)], 10)
                    rod((0, h, 0), (0, h+.006, 0), .112, ink, 10)
                    box((0, .62, .118), (.148, .061, .025), ink)
                    box((0, .665, .118), (.148, .029, .052), steel)
        for j in range(-5, 6):
            box((j*.13, .346, .465), (.121, .101, .329), bone, rot=(14, 0, 0))
            if j not in (-5, -2, 2, 5):
                box((j*.13+.064, .41, .42), (.058, .073, .193), navy, (14, 0, 0))
        for s in (-1, 1):
            box((s*.825, .282, .444), (.198, .23, .448), darkred, rot=(12, 0, 0), bevel=.028)
            rivet(s*.825, .239, .66, .067)
        box((0, .174, .449), (1.606, .125, .406), wood, bevel=.021)


def mushroom():
    lathe([(0, .158, ''), (.245, .113, bone), (.435, .176, 'cedd9d'), (.55, .204, sun),
           (.584, .457, '88b349'), (.635, .492, 'b6ff33'), (.812, .391, '52ce36'),
           (.929, .253, '83dd29'), (.966, .164, 'c9ff36')], 10)
    for j in range(7):
        a = j*tau/7
        ball((.377*sin(a), .804, .377*cos(a)), (.092, .044, .09), violet, 7, 4, (38, j*360/7, 0))
    for j in range(3):
        a = j*tau/3+.26
        ball((.196*sin(a), .936, .196*cos(a)), (.066, .043, .066), '692489', 6, 3)


def spores():
    lathe([(-.02, .34, ''), (.142, .485, iron), (.19, .486, gold), (.245, .425, '324d37')], 10)
    for p, r, s in [((0, .197, -.148), (-4, 0, -8), 1.27), ((-.34, .17, .067), (7, 0, 34), .99), ((.354, .164, .243), (15, 0, -29), .91)]:
        with transform(p, r, (s, s, s)):
            mushroom()
    with joint('Spores'):
        for x, y, z, r in [(-.805, 1.334, -.112, .083), (-.56, 1.52, -.217, .047), (.874, 1.195, .318, .087), (.984, 1.412, .048, .045), (-.16, 1.193, .604, .072)]:
            ball((x, y, z), r, '*caff3b', 6, 3)
    for j in range(7):
        with transform(rot=(0, j*360/7, 0)):
            rod((0, .184, .198), (.107, .40, .705), .117, '1b7a3a', 5, 0)


def wisp(root, h, w, bend, outer, light):
    # Split flame with a helical lean, carried by a second, brighter tongue.
    with transform(root, scale=(w, h, w)):
        rod((0, 0, 0), (.077, .34, 0), .37, outer, 6, .465)
        rod((.077, .34, 0), (bend*.5, .66, -.08), .465, outer, 6, .264)
        rod((bend*.5, .66, -.08), (bend, 1, .033), .264, outer, 6, 0)
        rod((.06, .02, .22), (.115, .2, .26), .146, light, 5, .251)
        rod((.115, .2, .26), (bend*.25, .611, .236), .251, light, 5, 0)


def death():
    with transform(rot=(0, 22, 0)):
        lathe([(-.02, .224, ''), (.07, .338, navy), (.118, .418, gold),
               (.178, .565, iron), (.235, .578, violet), (.274, .57, navy),
               (.282, .535, '*bf49fa')], 10)
        for j in range(7):
            a = 2*pi*j/7
            with transform(rot=(0, j*360/7, 0)):
                wisp((0, .252, .35), .27+.11*(j%3), .424, (-1)**j*.51, violet, '*ef86ff')
        for s in (-1, 1):
            wisp((.555*s, .54, -.055), .693, .342, s*.73, '5920a3', '*ae4fff')
        with joint('Skull'):
            with transform((0, 1.10, 0), rot=(-12, 0, -6)):
                # Skull, widest across the temples. Four planes keep the eyes legible.
                ball((0, .039, -.062), (.534, .515, .458), 'f4dea0', 10, 6)
                face = [(-.292, -.239), (-.425, -.217), (-.515, .113), (-.4, .327), (-.237, .443),
                      (.217, .443), (.414, .329), (.507, .123), (.431, -.217), (.298, -.239), (.24, -.307), (-.24, -.307)]
                plate(face, .161, .306, bone)
                for s in (-1, 1):
                    with transform(scale=(s, 1, 1)):
                        plate([(.063, .036), (.362, .155), (.446, .103), (.388, -.102), (.172, -.153), (.075, -.075)], .33, .066, ink)
                        gem(.216, -.008, .365, .071, '*b747ff')
                        gem(.216, .013, .401, .038, '*fff3fe')
                        plate([(.051, .068), (.38, .178), (.431, .142), (.347, .254), (.168, .206)], .31, .102, 'ffe99e')
                        plate([(.234, -.204), (.442, -.131), (.479, -.17), (.442, -.261), (.325, -.291)], .228, .207, 'f9db98')
                        for j in (0, 1):
                            box((s*(.064+j*.134), -.339, .233), (.109, .192-j*.056, .158), bone, (0, 0, s*(6+j*4)), bevel=.014)
                plate([(-.072, -.231), (.072, -.231), (0, -.085)], .32, .022, ink)
                # Tiny inherited crack along the brow.
                plate([(.075, .446), (.016, .36), (.056, .352), (-.006, .255), (.09, .358), (.05, .379), (.123, .446)], .318, .023, '976249')


def brazier():
    lathe([(-.038, .269, ''), (.082, .327, navy), (.126, .344, gold),
           (.203, .527, darkred), (.494, .719, iron), (.563, .756, brass), (.65, .766, gold),
           (.675, .695, 'ff4814'), (.683, .649, '*ffca20')], 12)
    for j in range(6):
        with transform(rot=(0, 60*j+10, 0)):
            beam((0, .154, .401), (0, .514, .70), .113, navy)
            rivet(0, .419, .642, .052, gold)
    for s in (-1, 1):
        with transform((s*.833, .522, 0)):
            ring((0, 0, 0), .204, .068, brass, (0, 0, 1), 8, 5)
            box((-.092*s, .047, 0), (.195, .143, .208), gold, bevel=.025)
        with joint('Flame'):
            with transform(rot=(0, 0, -s*6)):
                wisp((s*.273, .637, .04), .712, .495, s*.408, 'dc2511', '*ff850f')
    with joint('Flame'):
        wisp((.022, .649, -.11), 1.032, .727, -.346, 'ff4909', '*ffba0a')
        wisp((-.221, .64, .324), .594, .43, .489, '*ff8307', '*fff489')
        wisp((.208, .643, .27), .473, .315, .491, '*ffd219', '*fffea2')
        gem(.486, 1.504, -.108, .049, '*ffbc14')
        gem(-.589, 1.372, .19, .059, '*ff5906')
        gem(.236, 1.64, .008, .036, '*fff464')


def fork():
    with transform(rot=(0, 15, 0)):
        lathe([(-.025, .239, ''), (.072, .326, gold), (.148, .257, iron),
               (.342, .19, navy), (.413, .237, gold), (.488, .23, iron)], 10)
        for s in (-1, 1):
            with joint('Fork' if s < 0 else 'Twin'):
                with transform(scale=(s, 1, 1)):
                    plate([(-.085, .296), (.357, .296), (.631, .546), (.631, 1.474),
                           (.389, 1.474), (.389, .683), (.262, .555), (-.085, .555)], 0, .365, iron)
                    box((.509, .99, 0), (.246, .882, .355), steel, bevel=.027)
                    box((.509, .972, .178), (.082, .599, .028), '*44eaff')
                    box((.509, 1.385, 0), (.306, .251, .387), blue, bevel=.031)
                    for h in (.636, 1.278, 1.493):
                        box((.509, h, 0), (.314, .096, .406), gold, bevel=.019)
                    box((.51, 1.58, 0), (.24, .097, .311), '*77faff', bevel=.027)
        rivet(0, .412, .192, .172, brass)
        rivet(0, .412, .226, .11, navy)
        rivet(0, .412, .267, .075, '*6affff')
        bolt = [(-.404, 1.425), (-.288, 1.425), (.153, 1.642), (.051, 1.203),
              (.43, 1.436), (.43, 1.31), (-.251, .852), (-.051, 1.435), (-.339, 1.318), (-.404, 1.318)]
        plate(bolt, .016, .118, '*46fbff')


def chimes():
    with transform(rot=(0, 14, 0)):
        # Harp-backed frame, hanging crystal pipes.
        box((0, .054, -.082), (1.786, .118, .446), navy, bevel=.025)
        for s in (-1, 1):
            beam((s*.714, .035, -.158), (s*.898, 1.24, -.158), .135, blue)
            box((.72*s, .147, -.158), (.196, .128, .21), gold)
            rivet(.721*s, .153, -.044, .048, navy)
            gem(.915*s, 1.33, -.069, .152, '55ddff')
        box((0, 1.252, -.046), (2.122, .16, .265), iron, bevel=.029)
        box((0, 1.332, -.044), (2.149, .058, .282), '9beeff')
        with joint('Chimes'):
            for j in range(-2, 3):
                x = .31*j
                with transform((x, .156+abs(j)*.164, .111)):
                    h = .921-abs(j)*.164
                    rod((0, h, 0), (0, 1.114-abs(j)*.164, -.055), .026, gold, 6)
                    lathe([(0, 0, ''), (.231, .138, '*9dfaff'), (.283, .144, '47cbfc'),
                           (h-.093, .116, '2a94f8'), (h-.032, .139, '9aefff'), (h, .113, gold)], 6)
                    plate([(-.103, .214), (-.049, .239), (-.051, h-.143), (-.094, h-.105)], .1, .042, '*caffff')
        with transform((0, 1.345, .139)):
            for j in range(3):
                box((0, 0, 0), (.049, .498, .049), '*bafcff', rot=(0, 0, j*60))
            rivet(0, 0, .033, .081, blue)
            rivet(0, 0, .071, .046, '*ffffff')


def chapel():
    with transform(rot=(0, 10, 0)):
        box((0, .06, 0), (1.943, .134, .571), wood, bevel=.025)
        box((0, .133, 0), (1.976, .063, .582), brass)
        for x in (-.834, 0, .834):
            box((x, .527, 0), (.121, .936, .24), wood, bevel=.022)
            for h in (.24, .804):
                box((x, h, 0), (.159, .113, .279), iron)
                rivet(x, h, .14, .044, gold)
        for s in (-1, 1):
            with joint('Bell' if s < 0 else 'Twin'):
                with transform((s*.412, .38, 0), scale=(.514, .578, .514)):
                    bell()
        box((0, .944, 0), (2.08, .166, .329), grain, bevel=.018)
        # Overhanging split-pitched roof, with gold rising carved terminals.
        plate([(-1.078, .975), (-.595, 1.058), (0, 1.522), (.595, 1.058), (1.078, .975)], 0, .697, wood)
        for s in (-1, 1):
            with transform(scale=(s, 1, 1)):
                for j in range(4):
                    box((.103+j*.184, 1.477-j*.126, 0), (.31, .103, .921), '237978' if j%2 == 0 else '11525f', (0, 0, -34), .018)
                box((.902, 1.064, 0), (.444, .124, .928), '196a71', (0, 0, 6), .02)
                for z in (-.456, .456):
                    beam((-.02, 1.56, z), (.718, 1.052, z), .086, gold)
                    beam((.702, 1.056, z), (1.14, 1.118, z), .083, gold)
                    rod((1.08, 1.11, z), (1.185, 1.318, z), .079, sun, 6, 0)
        box((0, 1.57, 0), (.124, .105, 1.058), brass, bevel=.02)
        rivet(0, 1.224, .359, .176, darkred)
        rivet(0, 1.224, .396, .13, gold)
        rivet(0, 1.224, .434, .084, navy)
