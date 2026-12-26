"""Tidal whale and phoenix, with independently articulated wings."""
from math import cos, sin, tau

import numpy as np

from .kit import GOLD, ball, beam, box, joint, ring, rod, transform, tri

Z = np.array([0., 0., 1.])
navy = '172855'
lagoon = '007eab'
ocean = '125294'
tide = '1ed6db'
foam = '*99fff6'
pale = 'bcf9ff'
sun = 'ffb32a'
glow = '*ffda51'
ice = '*66ffff'
flame = 'cc232c'
magma = 'ff550d'


def faceted(a, b, w, t, c, d, e, bend=(0, 0, 0), base=.31):
    a = np.array(a)
    b = np.array(b)
    axis = b-a
    u = np.cross(axis, Z)
    u = u/np.linalg.norm(u)
    ctr = a+base*axis+bend
    span = [ctr+w*u, ctr+t*Z, ctr-w*u, ctr-t*Z]
    for j in range(4):
        tri(span[j-1], span[j], a, [d, c, d, e][j])
        tri(span[j-1], span[j], b, [e, c, d, e][j])


def socket(color):
    for y, h, ra, rb, c in [(0, .12, .43, .55, navy), (.09, .06, .55, .57, sun), (.15, .16, .53, .69, color), (.29, .06, .69, .66, sun)]:
        rod((0, y, 0), (0, y+h, 0), ra, c, 12, rb)
    for j in range(10):
        with transform(rot=(0, 36*j, 0)):
            box((0, .22, .59), (.085, .085, .053), GOLD, (0, 0, 45))


def whale():
    socket(ocean)
    # Individually tapered water crests
    for j in range(11):
        with transform(rot=(0, j*360/11, 0)):
            y = .58+.24*cos(j*2.83)
            a = (0, .26, .27)
            b = (.08, y, .86)
            faceted(a, b, .291, .21, lagoon, tide, ocean, (0, .07, 0), .55)
            faceted((0, .31, .52), (.08, y+.03, .86), .159, .06, foam, tide, pale, (0, .03, .046), .69)
            if j%2 == 0:
                ball((-.03, y+.19, .95), (.066, .118, .074), foam, 6, 3, (10, 0, -13))
    with joint('Whale'):
        # Head, barrel and upturned tail in one continuous hull
        with transform((0, .01, .14), (-14, 22, 0)):
            sections = [(-1.30, 1.52, .17, .22), (-1.18, 1.417, .42, .49), (-.94, 1.309, .596, .665), (-.53, 1.229, .659, .715), (-.06, 1.139, .585, .642), (.34, 1.048, .445, .501), (.667, 1.066, .258, .302), (.91, 1.247, .182, .183), (1.019, 1.53, .129, .15)]
            rings = []
            for x, y, h, d in sections:
                rings.append([(x, y+h*cos(tau*j/14), d*sin(tau*j/14)) for j in range(14)])
            for k, (a, b) in enumerate(zip(rings, rings[1:])):
                for j in range(14):
                    c = [ocean, ocean, '166db4', navy, lagoon, pale, 'f1ffff', 'f1ffff', pale, lagoon, navy, '166db4', ocean, ocean][j]
                    if k == 1 and j in [1, 2, 3, 10, 11, 12]:
                        c = '10659e'
                    i = (j+1)%14
                    tri(a[j], a[i], b[i], c)
                    tri(a[j], b[j], b[i], c)
            for k in [0, -1]:
                for j in range(14):
                    tri(rings[k][j-1], rings[k][j], (sections[k][0], sections[k][1], 0), ocean if j < 5 or j > 9 else pale)
            for s in [-1, 1]:
                with transform(scale=(1, 1, s)):
                    # the pleats under the lower jaw and a curved mouth line
                    for j in range(1, 6):
                        a, b, c = rings[j][4:7]
                        rod(a, b, .016, '137394', 5)
                        rod(b, c, .016, '137394', 5)
                    for j in range(4):
                        rod(rings[j][4], rings[j+1][4], .04, navy, 6)
                    ball((-.498, 1.32, .68), (.154, .161, .064), navy, 10, 5)
                    ball((-.511, 1.334, .729), (.108, .106, .039), GOLD, 10, 5)
                    ball((-.546, 1.348, .761), (.058, .074, .023), navy, 8, 4)
                    ball((-.568, 1.38, .782), .026, '*ffffff', 6, 4)
                    beam((-.709, 1.485, .625), (-.259, 1.56, .589), .062, sun)
                    faceted((-.108, 1.155, .467), (.491, .604, 1.098), .218, .136, '258bc2', ocean, navy, (0, -.092, .075), .51)
                    faceted((-.022, 1.101, .63), (.421, .64, 1.083), .071, .11, foam, tide, ocean, (0, -.038, .074), .44)
                    faceted((.952, 1.398, 0), (1.015+s*.563, 2.025, .333), .226, .115, tide, ocean, navy, (.092*s, .13, 0), .52)
            faceted((.241, 1.392, 0), (.665, 1.918, -.13), .174, .096, ocean, navy, navy, (-.08, .074, 0))
            # a forked spout and beads
            for s in (-1, 1):
                rod((-.633, 1.758, 0), (-.625+s*.109, 2.067, 0), .078, tide, 6, .064)
                rod((-.625+s*.109, 2.067, 0), (-.625+s*.308, 2.17, 0), .065, ice, 6, .038)
                ball((-.625+s*.35, 2.14, 0), (.072, .093, .076), foam, 6, 4)
            # anchor on the near flank
            with transform((.388, 1.134, .59), (0, 17, -22)):
                ring((0, .369, 0), .106, .037, GOLD, n=10)
                rod((0, .28, 0), (0, -.234, 0), .051, GOLD, 6)
                rod((-.181, .165, 0), (.181, .165, 0), .042, GOLD, 6)
                for s in (-1, 1):
                    rod((0, -.234, 0), (.211*s, -.141, 0), .047, GOLD, 5)
                    rod((.206*s, -.156, 0), (.24*s, -.021, 0), .08, GOLD, 5, 0)


def phoenix():
    socket('902838')
    with joint('Phoenix'):
        with transform((0, 0, .205), (-14, 17, 0)):
            for s in [-1, 1]:
                with transform(scale=(s, 1, 1)):
                    for j in range(3):
                        a = (.081, .429, -.19+.13*j)
                        b = (.67+.209*j+.05*cos(j), .24+.169*j, -.74+.11*j)
                        faceted(a, b, .155, .095, magma, 'ba1928', '841941', (0, .113, .04))
                    with joint('Wing' if s < 0 else 'Twin'):
                        # six curved primaries behind three tiered coverts
                        for j, (endx, endy) in enumerate([(1.073, .68), (1.351, .962), (1.472, 1.319), (1.544, 1.702), (1.486, 2.067), (1.179, 2.358)]):
                            a = (.218+.038*j, .743+.081*j, -.08-.018*j)
                            b = (endx, endy, -.222-.043*j)
                            faceted(a, b, .194, .099, ['961d36', 'b7202a', 'ee3121', 'fb4022', 'ff7218', 'ff9c17'][j], 'bc202d', '82274a', (.177, .066, 0), .52)
                            faceted(np.array(a)+[.187, .04, .11], np.array(b)+[0, -.016, .031], .059, .029, 'ffb523', 'ff6512', 'f5701b', (.06, .018, .02), .48)
                        for j in range(5):
                            a = (.13, .732+.035*j, .079)
                            b = (.797+.078*j, .756+.253*j, -.023*j)
                            faceted(a, b, .108, .089, sun, magma, flame, (.092, -.041, .034), .61)
                        faceted((.101, .836, .115), (.862, 1.517, .007), .174, .108, glow, sun, magma, (.071, .032, .096))
                        # flickering sparks around the raised wings
                        for j, (x, y) in enumerate([(1.49, .721), (1.601, 1.001), (.784, 2.024)]):
                            faceted((x, y, -.12), (x+.046, y+.192, -.12), .048, .046, glow, sun, magma)
            for j in range(-2, 3):
                faceted((0, .832, .165), (j*.319, .08+abs(j)*.093, .622-.066*abs(j)), .141, .088, sun, magma, flame, (0, 0, .049), .55)
            ball((0, .842, .184), (.353, .569, .336), flame, 9, 5)
            for s in (-1, 1):
                for j in range(3):
                    faceted((s*.286, .866+j*.15, .279), (0, .486+j*.134, .557), .104, .094, sun, 'f8770c', flame, (0, .001, .079))
            ball((0, .766, .52), (.145, .195, .057), navy, 6, 4)
            ball((0, .774, .572), (.096, .145, .041), ice, 6, 4)
            # eagle head with a swept crown, hooked beak and bright brows
            with transform((-.032, 1.359, .261), (0, -18, 0)):
                rod((0, -.436, -.096), (0, .046, 0), .217, 'ff8c12', 8, .318)
                ball((0, .077, .081), (.342, .34, .351), magma, 10, 6)
                for s in [-1, 1]:
                    with transform(scale=(s, 1, 1)):
                        faceted((.078, .232, -.086), (.358, .684, -.492), .14, .136, sun, magma, flame)
                        faceted((.122, .094, .016), (.513, -.253, -.048), .135, .121, magma, flame, 'a9152a')
                        ball((.17, .102, .355), (.159, .102, .068), navy, 8, 4, (0, 28, 21))
                        ball((.168, .104, .412), (.095, .046, .039), '*fff5ab', 8, 4, (0, 23, 21))
                        rod((.026, .117, .448), (.387, .333, .077), .055, sun, 5, .078)
                        rod((.347, .312, .13), (.449, .419, -.027), .092, GOLD, 5, 0)
                faceted((0, .282, .088), (0, .877, -.232), .136, .122, glow, sun, flame, (0, .015, .076), .49)
                rod((0, .029, .311), (0, -.043, .641), .165, GOLD, 5, .088)
                rod((0, -.042, .627), (0, -.214, .597), .101, sun, 5, 0)


def build(i):
    (whale if i == 94 else phoenix)()
