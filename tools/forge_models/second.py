"""Upper assemblies of the seven double fusions."""
from math import cos, pi, sin

import numpy as np

from .kit import BRASS, GOLD, IRON, IVORY, PURPLE, SILVER, ball, box, joint, plate, ring, rod, transform, tri


y_axis = np.array([0., 1., 0.])
aqua, zap, sky = '*46e8ff', '*ccffff', '0a9ade'
amber, lemon, honey = 'ec8c1f', '*fff38b', 'ffcd4e'
navy, pewter = '192c4b', '436588'


def tube(points, r, color, sides=8):
    for a, b in zip(points, points[1:]):
        rod(a, b, r, color, sides)
    for p in points[1:-1]:
        ball(p, r, color, sides, 4)


def seat(color=navy, trim=GOLD, scale=.35):
    for bottom, top, r, s, c in [(0, .065, .98, 1.08, trim), (.065, .19, 1.05, .79, color), (.19, .235, .8, .85, trim)]:
        rod((0, bottom, 0), (0, top, 0), r*scale, c, 10, s*scale)


def star(c, r, color, depth=.08, count=5):
    with transform(c):
        outline = []
        for i in range(count*2):
            angle = pi*i/count
            size = r*(.44 if i%2 else 1)
            outline.append((size*sin(angle), size*cos(angle)))
        plate(outline, 0, depth, color)
        for i in range(0, count*2, 2):
            tri((*outline[i-1], depth/2), (*outline[i], depth/2), (0, 0, depth/2+r*.42), lemon)


def anchor():
    seat(navy, GOLD, .39)
    with joint('Anchor'):
        with transform((0, 0, .21), (-16, 14, -7)):
            # Forged flukes with a continuous cutting edge on each side.
            plate([(-.15, .22), (.15, .22), (.12, 1.52), (-.12, 1.52)], 0, .265, pewter)
            plate([(-.06, .22), (.06, .22), (.04, 1.52), (-.04, 1.52)], .14, .04, sky)
            ring((0, 1.655, 0), .205, .07, GOLD, n=12)
            ring((0, 1.655, .04), .15, .024, aqua, n=12)
            box((0, 1.23, 0), (1.2, .155, .235), navy, bevel=.024)
            for side in (-1, 1):
                with transform(scale=(side, 1, 1)):
                    box((.526, 1.23, 0), (.125, .216, .31), GOLD, bevel=.019)
                    plate([(-.04, .105), (.442, .237), (.804, .49), (1.018, .908), (.727, .712), (.387, .482), (-.04, .38)], 0, .275, navy)
                    plate([(-.04, .118), (.442, .25), (.804, .495), (.937, .757), (.754, .58), (.395, .359), (-.04, .225)], .145, .04, SILVER)
                    plate([(.492, .742), (.852, .606), (1.118, .565), (.975, 1.131)], 0, .29, pewter)
                    plate([(.843, .661), (1.118, .565), (.975, 1.131)], .154, .035, sky)
                    plate([(.492, .742), (.787, .767), (.975, 1.131)], .154, .031, aqua)
                    # Forked current from the stock into the tips.
                    tube([(.52, 1.234, .163), (.682, 1.458, .148), (.721, 1.237, .158), (.934, 1.35, .116), (.958, 1.07, .116)], .039, sky, 5)
                    tube([(.52, 1.234, .19), (.682, 1.458, .175), (.721, 1.237, .185), (.934, 1.35, .151), (.958, 1.07, .15)], .023, zap, 5)
            for h in (.4, 1.24, 1.426):
                rod((0, h-.053, 0), (0, h+.053, 0), .224, GOLD, 8)
            # Interlocked links spiral around the central shaft.
            for j in range(16):
                with transform((0, 1.117-.044*j, 0), (0, -62+30*j, 0)):
                    with transform((0, 0, .203), (0, 64*(j%2), -22), (1.34, .83, 1)):
                        ring((0, 0, 0), .071, .029, GOLD, n=8, sides=5)
            ball((0, .313, .166), (.18, .18, .087), BRASS, 8, 4)
            plate([(0, .485), (.112, .315), (0, .155), (-.112, .315)], .246, .053, aqua)


def petal(origin, theta, length, width, depth, base, shade):
    with transform(origin, (0, 0, theta)):
        root = (0, 0, 0)
        left = (-width, length*.46, depth*.29)
        right = (width, length*.46, depth*.29)
        end = (0, length, depth)
        ridge = (0, length*.47, depth*.29+width*.52)
        back = (0, length*.47, depth*.29-width*.69)
        for a, b, col in [(root, left, shade), (left, end, base), (end, right, base), (right, root, shade)]:
            tri(a, b, ridge, col)
            tri(b, a, back, shade)


def bloom():
    seat('215440', GOLD, .38)
    emerald, green, apple = '065940', '18a94a', 'a4ee24'
    pink, red, berry = 'ff5987', 'c32469', '782057'
    tube([(0, .12, 0), (-.08, .61, 0), (0, 1, -.04)], .195, emerald)
    with transform((0, 0, .275), (-19, 16, 0)):
        for s in (-1, 1):
            with transform(scale=(s, 1, 1)):
                petal((.015, .235, 0), -65, 1.02, .246, -.15, apple, green)
                petal((0, .206, .05), -84, .79, .174, .32, green, emerald)
                path = [(.15, .237, -.09), (.65, .39, -.08), (.997, .692, .06), (1.105, 1.049, .14), (.983, 1.298, .228)]
                tube(path, .083, emerald)
                rod(path[-1], (.84, 1.378, .304), .094, apple, 6, 0)
                for i in range(1, 4):
                    p = np.array(path[i])
                    rod(p, p+np.array((.195, (i-2)*.162, .11)), .084, 'f99d3e', 6, 0)
        with joint('Bloom'):
            with transform((0, 1.038, 0)):
                for j in range(9):
                    theta = j*40
                    petal((0, 0, -.041), theta, .885, .247, -.13, red, berry)
                    petal((0, 0, .03), theta+20, .733, .238, .256, pink, red)
                ball((0, 0, -.09), (.531, .527, .318), emerald)
                ring((0, 0, .203), .362, .09, berry, n=12)
                ball((0, 0, .205), (.355, .37, .295), 'ffc833', 12, 6)
                ball((.036, .018, .434), (.206, .269, .093), '9632cc')
                ball((.053, .019, .505), (.093, .233, .056), '180937', 8, 4)
                ball((-.014, .126, .555), .054, '*ffffff', 7, 4)
                for s in (-1, 1):
                    for i in (-1, 0, 1):
                        rod((.204*i, s*(.388-.044*abs(i)), .278), (.182*i, s*(.223-.046*abs(i)), .414), .071, IVORY, 6, 0)


def moon():
    seat('372685', GOLD)
    rod((0, .12, 0), (0, .91, -.085), .128, navy, 8)
    # A sweeping crescent of blue enamel, with ivory and gold edges.
    with transform((0, .914, 0), (-18, 10, 0)):
        for s in (-1, 1):
            with transform(scale=(s, 1, 1)):
                curve = [(0, -.18), (.395, -.116), (.774, .094), (1.051, .405), (1.227, .869), (1.111, .294), (.892, -.177), (.521, -.488), (0, -.586)]
                plate(curve, -.048, .31, GOLD)
                plate([(0, -.218), (.423, -.15), (.793, .052), (1.047, .339), (1.163, .633), (1.049, .264), (.823, -.18), (.498, -.426), (0, -.523)], .122, .05, '343597')
                plate([(0, -.484), (.51, -.392), (.857, -.136), (1.109, .337), (.893, -.186), (.522, -.488), (0, -.586)], .16, .031, 'b7cafa')
                star((.509, -.267, .176), .104, lemon, .024, 4)
                star((.788, -.032, .176), .055, IVORY, .02, 4)
                rod((1.22, .849, -.04), (0, .005, -.757), .018, lemon, 6)
                star((.666, .426, -.126), .126, lemon, .038, 4)
        with joint('Star'):
            rod((0, 0, -.77), (0, 0, .84), .079, GOLD, 8)
            for h in (-.6, -.41):
                box((0, 0, h), (.082, .374, .207), PURPLE, (0, 0, 0), .02)
        ball((0, -.198, .001), (.311, .291, .294), navy)
        ring((0, -.108, .205), .193, .038, GOLD)
        ring((0, .011, .545), .321, .028, '*9aafff', n=12)
        with joint('Star'):
            star((0, .044, .796), .441, GOLD, .154)
            star((0, .044, .895), .279, lemon, .04)


def mine():
    seat(navy, amber, .485)
    with transform((0, 0, .159), (-11, 11, 0)):
        rod((0, .186, 0), (0, .317, 0), .33, pewter)
        ring((0, .313, 0), .263, .043, aqua, y_axis)
        for s, col, glow in [(-1, 'd72537', '*ff6854'), (1, '095cdd', aqua)]:
            with transform(scale=(s, 1, 1)):
                # Racetrack electromagnet with steel pole caps.
                plate([(.12, .05), (.58, .064), (.995, .474), (1.112, 1.04), (.974, 1.42), (.732, 1.314), (.804, .99), (.718, .637), (.476, .401), (.12, .379)], 0, .485, col)
                box((.915, 1.342, 0), (.342, .273, .54), SILVER, (0, 0, 20), .028)
                box((.974, 1.165, 0), (.338, .077, .52), navy, (0, 0, 20), .012)
                box((.861, 1.482, 0), (.285, .043, .423), glow, (0, 0, 20), .009)
                tube([(.33, .209, .254), (.513, .211, .254), (.852, .554, .254), (.968, 1.039, .254)], .035, glow, 6)
                tube([(.864, 1.48, .06), (.719, 1.606, .02), (.695, 1.399, .13), (.442, 1.327, .09)], .032, glow, 5)
                for j in range(3):
                    box((.405+.088*j, .282+.086*j, 0), (.051, .454, .543), GOLD, (0, 0, 44), .01)
        with joint('Mine'):
            with transform((0, 1.093, 0), (-8, 18, -10)):
                ball((0, 0, 0), .502, navy, 10, 6)
                for lat, count in [(0, 8), (-46, 5), (46, 5), (90, 1)]:
                    for j in range(count):
                        with transform(rot=(0, j*360/count+lat*.47, 0)):
                            with transform(rot=(-lat, 0, 0)):
                                rod((0, 0, .428), (0, 0, .5), .132, IRON, 7, .097)
                                rod((0, 0, .49), (0, 0, .747), .095, SILVER, 7, 0)
                for s in (-1, 1):
                    ring((0, .128*s, 0), .459, .022, aqua, y_axis, n=12)


def flame(x, y, z, height, width):
    with transform((x, y, z), scale=(width, height, width)):
        plate([(-.59, 0), (-1, .299), (-.64, .7), (-.44, .478), (.16, 1), (.41, .478), (.834, .603), (.878, .242), (.37, 0)], 0, .677, 'f63810')
        plate([(-.478, .044), (-.599, .338), (-.3, .299), (.081, .704), (.47, .22), (.292, .045)], .37, .17, '*ff9d02')
        plate([(-.25, .04), (.052, .411), (.219, .04)], .488, .087, lemon)


def tiki():
    seat('913a1d', GOLD, .42)
    with joint('Mask'):
        with transform((0, 0, .289), (-19, 15, 0)):
            for s in (-1, 1):
                with transform(scale=(s, 1, 1)):
                    for j, (tilt, col, shadow) in enumerate([(30, 'ef3034', 'ae1b2e'), (59, 'ffa31a', 'd44018'), (90, '19bcc7', '116987')]):
                        with transform((.297, .984-.094*j, -.193), (0, 0, -tilt)):
                            petal((0, 0, 0), 0, .973, .182, -.22, col, shadow)
                            rod((0, .24, .046), (0, .82, -.103), .029, honey, 5, .008)
                    flame(.562, 1.253, -.251, .577, .2)
                    ring((.638, .627, .013), .184, .051, GOLD, n=10)
            flame(0, 1.14, -.121, .829, .319)
            outline = [(-.357, .146), (-.612, .55), (-.69, 1.247), (0, 1.125), (.69, 1.247), (.612, .55), (.357, .146)]
            plate(outline, 0, .49, '672218')
            plate([(-.318, .181), (-.562, .555), (-.626, 1.175), (0, 1.092), (.626, 1.175), (.562, .555), (.318, .181)], .243, .086, 'bd5121')
            plate([(-.32, .236), (-.39, .476), (.39, .476), (.32, .236)], .294, .099, '3b1319')
            for s in (-1, 1):
                with transform(scale=(s, 1, 1)):
                    plate([(.045, .828), (.568, 1.09), (.511, .69), (.158, .639)], .328, .155, '43172b')
                    plate([(.122, .821), (.491, .98), (.431, .766), (.221, .736)], .413, .046, '*ffc01a')
                    plate([(.04, .814), (.62, 1.102), (.664, 1.257), (.049, 1.031)], .442, .101, 'ec2922')
                    plate([(.067, .891), (.615, 1.173), (.635, 1.244), (.075, .987)], .51, .032, IVORY)
                    for j in range(2):
                        box((.435, .637-.092*j, .31), (.237, .045, .054), '17dcce', (0, 0, 22))
                    rod((.282, .482, .378), (.223, .17, .409), .092, IVORY, 5, 0)
                    box((.069, .431, .353), (.104, .079, .063), honey)
            rod((0, 1.09, .427), (0, .562, .455), .047, GOLD, 5, .164)
            box((0, .151, .278), (.691, .096, .217), GOLD, bevel=.021)
            ball((0, 1.172, .457), (.117, .162, .083), '08e9dd', 6, 4)


def ghost():
    seat('3651ac', aqua, .336)
    with transform((0, 0, .285), (-19, 14, 0)):
        for s in (-1, 1):
            with transform(scale=(s, 1, 1)):
                petal((.131, .109, -.089), -42, 1.2, .37, -.251, '26519b', '183265')
                petal((.377, .243, .017), -59, .83, .198, -.059, '3c90df', '185395')
                petal((.34, .32, -.1), -26, .972, .19, -.38, aqua, sky)
        with joint('King'):
            ball((0, .971, 0), (.571, .559, .454), 'c4f7ff', 10, 6)
            box((0, .69, .156), (.648, .358, .51), 'a7dbfd', bevel=.066)
            for j in range(-3, 4):
                x = .134*j
                with transform((x, .731+.029*abs(j), .338-.061*abs(j)), (0, 0, 12*j)):
                    rod((0, 0, 0), (0, -.704+.122*abs(j), .082), .157, sky if j%2 else '59dcfe', 5, 0)
                    rod((0, -.026, .082), (0, -.63+.122*abs(j), .094), .09, aqua, 5, 0)
            for s in (-1, 1):
                with transform(scale=(s, 1, 1)):
                    ball((.243, .958, .354), (.198, .146, .11), '142459', 8, 4, (0, 23, 17))
                    ball((.254, .96, .433), (.124, .062, .047), aqua, 8, 4, (0, 23, 17))
                    rod((.062, 1, .48), (.505, 1.172, .26), .086, 'e6fcff', 5, .113)
                    rod((.027, .728, .451), (.564, .526, .338), .096, 'd3fbff', 6, 0)
            plate([(0, .919), (.089, .771), (-.089, .771)], .474, .084, navy)
            rod((0, 1.24, 0), (0, 1.49, 0), .528, GOLD, 10, .592)
            rod((0, 1.286, 0), (0, 1.417, 0), .56, '1253bb', 10, .586)
            ring((0, 1.245, 0), .505, .05, GOLD, y_axis, n=10)
            for j in range(7):
                with transform(rot=(0, j*360/7, 0)):
                    height = 1.97 if j == 0 else 1.782
                    rod((0, 1.41, .462), (0, height, .659), .201, GOLD, 5, 0)
                    ball((0, 1.432, .61), (.115, .19, .076), aqua, 6, 4)


def harp():
    seat('562989', GOLD, .387)
    with transform((0, 0, .217), (-15, 12, 0)):
        ball((0, .326, 0), (.76, .241, .384), GOLD)
        ball((0, .379, .014), (.648, .213, .403), '6438b9')
        for s in (-1, 1):
            with transform(scale=(s, 1, 1)):
                for j in range(4):
                    with transform((.456, .41+j*.011, -.078), (0, 0, -64+11*j)):
                        length = .779+.133*j
                        with joint('Wing' if s < 0 else 'Twin'):
                            petal((0, 0, 0), 0, length, .179, -.33, 'fffeed', '96bdeb')
                            petal((0, .013, .047), 0, length*.649, .147, -.072, 'ffffff', 'c5e0ff')
                points = [(.286, .316, .122), (.638, .639, .103), (.721, 1.056, .092), (.645, 1.447, .066), (.423, 1.653, .095), (.263, 1.545, .117)]
                tube(points, .099, GOLD)
                tube([(x, y, z+.077) for x, y, z in points], .053, IVORY)
                ball((.297, 1.583, .138), (.18, .139, .133), 'fffdef')
                ball((.267, 1.616, .261), .036, navy)
                rod((.186, 1.544, .142), (.072, 1.415, .238), .079, amber, 5, 0)
                petal((.314, 1.638, .1), -39, .31, .073, -.02, GOLD, amber)
                star((.649, .82, .262), .163, lemon, .057, 4)
        tube([(-.679, 1.25, 0), (0, 1.368, 0), (.679, 1.25, 0)], .054, GOLD)
        for j in range(-3, 4):
            x = j*.138
            rod((x, .466, .033), (x, 1.368-.16*abs(x), .033), .021, '*ffdf88', 5)
        ring((0, .369, .432), .172, .039, GOLD, n=10)
        ball((0, .369, .437), (.162, .16, .099), '*ef79ff', 8, 4)


def build(i):
    (anchor, bloom, moon, mine, tiki, ghost, harp)[i-87]()
