"""A family of timber-mounted rotary weapons, with cast brass bearings."""
from math import cos, pi, sin, tau

import numpy as np

from .kit import ball, beam, box, joint, ring, rod, transform, tri


def vec(x=0, y=0, z=0):
    return np.array([x, y, z], float)


both = (-1, 1)
xx, yy, zz = np.eye(3)
oak, grain, iron, edge, deep = "904825", "bc6833", "253d59", "46617c", "11223c"
gold, sun, copper = "f9a635", "ffcf60", "b45121"
silver, white, blue = "a5c7dc", "efffff", "1985a7"


def mat(theta=0, lean=0):
    # local +Z normal, rotation around vertical then tilt the face skywards
    u = vec(cos(theta), 0, -sin(theta))
    n = vec(sin(theta), 0, cos(theta))
    return u, yy*cos(lean)-n*sin(lean), n*cos(lean)+yy*sin(lean)


def pt(u, v, a):
    return u*cos(a)+v*sin(a)


def panel(a, b, c, d, front, cl, side=None):
    """Four-sided plate, front says how far to extrude."""
    a, b, c, d = map(np.asarray, (a, b, c, d))
    if np.cross(b-a, c-a) @ front < 0:
        a, b, c, d = d, c, b, a
    off = [p+front for p in (a, b, c, d)]
    aa, bb, cc, dd = off
    tri(aa, bb, cc, cl)
    tri(aa, cc, dd, cl)
    tri(a, d, c, cl)
    tri(a, c, b, cl)
    for p, q in ((a, b), (b, c), (c, d), (d, a)):
        tri(p, q, q+front, side or cl)
        tri(p, q+front, p+front, side or cl)


def wing(a, b, c, d, cl, other=None):
    a, b, c, d = map(np.asarray, (a, b, c, d))
    if np.cross(b-a, c-a) @ (d-a) > 0:
        b, c = c, b
    tri(a, b, c, cl)
    tri(b, a, d, other or cl)
    tri(c, b, d, cl)
    tri(a, c, d, other or cl)


def drum(o, n, r, length, col, N=12):
    rod(o-n*length*.5, o+n*length*.5, r, col, N)


def foot(width=.94, accent=gold):
    box((0, .06, 0), (width, .19, .61), oak, bevel=.035)
    box((0, .18, 0), (width+.04, .105, .65), iron, bevel=.02)
    for s in both:
        box((s*(width/2-.117), .115, 0), (.127, .226, .668), accent, bevel=.016)
        drum(vec(s*(width/2-.117), .116, .342), zz, .038, .033, deep, 6)


def saw(c, r, normal, col, sgn=1, count=10):
    u, v, n = normal
    def mark(a, k, z=0):
        return c+pt(u, v, a)*(r*k)+n*z*r
    dt = tau/count
    drum(c, n, r*.742, .132*r, col, count*2)
    for j in range(count):
        a, b = j*dt*sgn, (j+1)*dt*sgn
        t = a+.77*dt*sgn
        # The tooth tapers to a single cutting edge
        h = mark(t, 1.04)
        p, q = mark(a, .71, -.063), mark(b, .72, -.063)
        s, w = mark(a, .71, .063), mark(b, .72, .063)
        tri(h, p, q, col)
        tri(h, s, w, white)
        tri(h, s, p, edge)
        tri(h, w, q, silver)
        tri(p, s, w, col)
        tri(p, w, q, col)
    for k in both:
        drum(c+k*n*r*.069, n, r*.57, .032*r, iron, count*2)
        ring(c+k*n*r*.087, r*.51, .033*r, gold, n, count*2, 5)
        for j in range(count//2):
            a = 2*dt*j
            p = mark(a, .365, k*.11)
            drum(p, n, .068*r, .071*r, edge, 6)
            drum(p+k*n*r*.025, n, .045*r, .038*r, gold, 6)
        drum(c+k*n*r*.11, n, r*.241, .103*r, copper, 8)
        drum(c+k*n*r*.18, n, r*.195, .08*r, gold, 8)
        drum(c+k*n*r*.233, n, r*.118, .05*r, deep, 6)
        drum(c+k*n*r*.262, n, r*.061, .035*r, '*fff5c3', 6)


def launcher():
    foot(1.36)
    c = vec(0, .881, 0)
    frame = mat(-.13, .14)
    u, v, n = frame
    for s in both:
        p = c-n*.18
        beam((s*.53, .15, 0), p, .17, grain)
        beam((s*.53, .15, 0), p-.25*v, .12, iron)
        beam((s*.49, .14, .12), (s*.9, .52, .33), .17, iron)
        beam((s*.8, .43, .28), (s*.9, .52, .33), .184, gold)
    with joint('Saw'):
        saw(c, .865, frame, silver, 1, 11)


def harpoon():
    foot()
    # Braided cable wound around horizontal capstan
    o = vec(0, .513, -.278)
    with joint('Winch'):
        drum(o, xx, .276, 1.19, deep)
    for s in both:
        with joint('Winch'):
            for x in (.064, .175, .286, .397):
                ring(o+s*xx*x, .303, .065, 'da8b43', xx, 12)
            drum(o+xx*s*.547, xx, .438, .145, iron)
            ring(o+xx*s*.611, .368, .042, gold, xx, 12)
            rod(o+xx*s*.612, o+xx*s*.722, .224, blue, 8, .153)
            drum(o+xx*s*.743, xx, .106, .08, gold, 8)
        beam((s*.31, .13, -.23), (s*.329, .943, -.43), .179, oak)
    with transform((0, .86, 0), (-21, -28, 0)):
        box((0, .055, -.26), (.426, .226, 1.51), grain, bevel=.035)
        for z in (-.877, .319):
            box((0, .055, z), (.47, .268, .208), iron, bevel=.024)
            box((0, .055, z+.08), (.483, .285, .054), gold)
        with joint('Hook'):
            rod((0, .236, -1.03), (0, .236, .84), .092, iron, 8)
            rod((0, .236, .37), (0, .236, .65), .14, gold, 8)
            # Barbs visible from both top and side
            with transform((0, .237, .56), (0, 0, -49)):
                for s in both:
                    wing(vec(0, 0, .886), vec(.426*s, 0, -.268), vec(0, .12, .143), vec(0, -.12, .143), silver, white)
                    wing(vec(0, 0, .743), vec(.161*s, 0, .053), vec(0, .136, .105), vec(0, -.135, .105), '209595', '49e6d9')
            for s in both:
                wing(vec(.03*s, .23, -.464), vec(.03*s, .23, -1.012), vec(s*.27, .26, -1.167), vec(s*.255, .33, -1.167), '13a6ac', '6fffe0')
            rod((0, .24, -1), (0, -.113, -1.185), .04, sun, 6)
            rod((0, -.113, -1.185), (0, -.34, -.6), .04, sun, 6)


def stone():
    foot(1.32)
    for s in both:
        beam((s*.3, .13, .02), (s*.867, .47, .02), .202, grain)
        beam((s*.76, .412, .02), (s*.869, .472, .02), .222, gold)
    u, v, n = mat(.15, .83)
    c = vec(0, 1.01, 0)
    with joint('Mill'):
        drum(c, n, .81, .466, iron, 12)
        for k in both:
            ring(c+k*n*.211, .796, .045, copper, n, 12)
            ring(c+k*n*.265, .35, .042, gold, n, 12)
            drum(c+k*n*.25, n, .268, .055, deep, 8)
            drum(c+k*n*.287, n, .176, .04, '*ff8831', 6)
            drum(c+k*n*.309, n, .106, .058, '*fff157', 6)
        for j in range(12):
            def p(a, R):
                return c+pt(u, v, (j+a)*tau/12)*R-n*.293
            tint = ['8a9495', '667890', '7f879c', '64768a'][j%4]
            panel(p(.036, .409), p(.082, .89), p(.986, .89), p(.947, .409), n*.589, tint, '55677d')
            if j%3 == 0:
                rod(p(.51, .68), p(.51, .68)+n*.626, .073, sun, 6)
            radial = pt(u, v, (j+.51)*tau/12)
            if j%3 == 1:
                rod(c+radial*.809, c+radial*.972, .173, edge, 4, .041)


def mine():
    foot(1.15)
    c = vec(0, .91, 0)
    with joint('Mine'):
        ball(c, .625, 'b52125', 12, 7)
        for sign in both:
            ring(c+yy*sign*.098, .592, .052, gold, yy, 12)
        drum(c, yy, .65, .14, deep)
        for j in range(8):
            p = pt(xx, zz, j*tau/8+.15)
            rod(c+p*.649, c+p*.696, .058, '*ffb035', 6)
        for j in range(5):
            d = pt(xx, zz, j*tau/5+.28)
            a = yy*.52+d*.854
            rod(c+a*.502, c+a*.713, .201, iron, 8, .169)
            rod(c+a*.667, c+a*.742, .18, gold, 8)
            rod(c+a*.723, c+a*1.022, .162, silver, 4, 0)
            e = .82*d-.571*yy
            rod(c+e*.508, c+e*.695, .175, iron, 8, .152)
            rod(c+e*.68, c+e*.845, .143, silver, 4, 0)
        drum(c+yy*.626, yy, .194, .113, iron, 8)
        drum(c+yy*.701, yy, .151, .078, '*ff4115', 8)
        drum(c+yy*.746, yy, .096, .058, '*fff500', 8)
    for s in both:
        beam((s*.23, .17, 0), (s*.62, .56, 0), .21, iron)
        drum(vec(s*.607, .51, .119), zz, .089, .092, gold, 6)


def flytrap():
    foot(.82, 'ebba48')
    drum(vec(0, .27, 0), yy, .36, .15, '26673f', 9)
    ring(vec(0, .365, 0), .34, .04, gold, yy, 10)
    pivot = vec(0, .986, -.33)
    rod((0, .29, 0), (0, .55, -.41), .168, '335938', 8)
    rod((0, .55, -.41), pivot, .169, '498a23', 8, .182)
    for s in both:
        # Broad pointed foliage
        root = vec(0, .312, -.02)
        tip = vec(s*1.07, .72, -.16)
        u = vec(.506*s, .679, .18)
        v = vec(.506*s, .44, .28)
        w = vec(.522*s, .543, -.412)
        wing(root, tip, u, v, '59a626', '398340')
        wing(root, tip, u, w, '90cc29', '498d3a')
        rod(u, tip, .036, 'b3ea3d', 5, 0)
    with transform(pivot, (0, -23, 0)):
        for s in both:
            with joint('Lower' if s < 0 else 'Upper'):
                with transform(rot=(-s*29-9, 0, 0)):
                    ball((0, s*.105, .43), (.738, .208, .578), '519724', 12, 6)
                    ball((0, s*.021, .469), (.682, .15, .546), 'b91740', 12, 6)
                    for k in range(10):
                        a, b = k*pi/10, (k+1)*pi/10
                        def lip(t):
                            return vec(.714*cos(t), s*.072, .43+.604*sin(t))
                        rod(lip(a), lip(b), .069, 'aaeb28', 7)
                        t = (k+.5+.19*s)*pi/10
                        ro = lip(t)
                        rod(ro, ro+vec(-ro[0]*.073, -s*(.171+.127*sin(t)), .033), .08, 'ffefba', 5, 0)
                    for x in [-.438, 0, .438]:
                        ball((x, s*(.317-.147*abs(x)), .41), (.088, .028, .088), 'd6f04d', 6, 4)
        ball((0, .164, .22), (.235, .228, .241), 'dd2d56', 8)
        ball((0, .121, .46), (.127, .131, .148), '*fff72d', 7)
        for s in both:
            rod((.583*s, -.438, .773), (.583*s, -.271, .773), .06, '*caff37', 6, 0)
            ball((s*.583, -.448, .773), .055, '*caff37', 7, 4)


def gem(o, h, r, col, shine=white):
    rod(o-yy*h*.6, o, .001, col, 5, r)
    rod(o, o+yy*h*.4, r, shine, 5, 0)


def moon():
    foot(.876, 'ebaf44')
    rod((0, .17, 0), (0, .6, -.082), .273, '48236c', 8, .174)
    for s in both:
        rod((.179*s, .275, 0), (.476*s, .512, 0), .124, gold, 5, 0)
    with joint('Moon'):
        # Convex outer edge and concave inner edge, luminous cutting bevel
        c = vec(.11, 1.049, 0)
        u, v, n = mat(.03, .16)
        def lunar(j, k, z):
            a = (j/14-.5)*pi
            h = sin(a)*.825
            x = -.877*cos(a)+.21+(.446*k)*cos(a)**1.4
            return c+u*(x*.966-h*.258)+v*(h*.966+x*.258)+n*z
        for j in range(14):
            for inner, outer, depth, tint in [(0, .255, .079, '*ffdc75'), (.255, .786, .134, '6e29aa'), (.786, 1, .084, '*dc9cff')]:
                panel(lunar(j, inner, -depth), lunar(j, outer, -depth), lunar(j+1, outer, -depth), lunar(j+1, inner, -depth), n*depth*2, tint, '962dbe')
            if j in [3, 5, 7, 9, 11]:
                drum(lunar(j, .51, .138), n, .053, .04, sun, 4)
        gem(c+u*.415+v*.039, .6, .176, '8e20fc', '*d994ff')
        ring(c+u*.414+v*.035, .333, .028, '*b365ff', n, 10)
        for x, y, r in [(.766, .304, .098), (-.926, .336, .073), (-.747, -.514, .067)]:
            gem(c+u*x+v*y, r*3, r, '*ffa733', '*ffec8c')


def furnace():
    foot(1.256)
    for s in both:
        beam((s*.51, .17, 0), (s*.762, .903, 0), .203, iron)
        drum(vec(s*.801, .931, .022), xx, .177, .246, copper, 8)
        drum(vec(s*.926, .931, .022), xx, .122, .11, gold, 8)
    with joint('Bowl'):
        with transform((0, .923, 0), (22, -7, 0)):
            rod((0, -.56, 0), (0, .43, 0), .425, deep, 10, .713)
            drum(vec(0, -.477, 0), yy, .473, .123, copper, 10)
            drum(vec(0, .397, 0), yy, .727, .129, iron, 10)
            ring(vec(0, .424, 0), .685, .056, gold, yy, 10)
            drum(vec(0, .465, 0), yy, .613, .037, '*ff4514', 10)
            drum(vec(0, .491, 0), yy, .446, .024, '*ffab14', 10)
            for k in range(10):
                unit = pt(xx, zz, k*tau/10)
                rod(unit*.465-yy*.423, unit*.68+yy*.31, .039, 'cc6431', 5)
            for k in range(5):
                p = pt(xx, zz, k*tau/5+.19)*.32
                ball(p+vec(0, .506, 0), (.12, .046, .09), '*ffe438', 7, 4)
            for s in both:
                beam((s*.182, .44, .54), (s*.181, .39, 1.018), .129, iron)
            box((0, .462, .752), (.27, .088, .532), '*ff9912')
            box((0, .499, .757), (.125, .042, .521), '*ffdf3f')
            for x, z, d in [(-.1, .38, .216), (.195, .17, .172), (.042, -.42, .156)]:
                p = vec(x, .51, z)
                rod(p, p+yy*d, .098, '*ffb418', 5, 0)
        for x, z, d in [(0, .945, .489), (.107, .91, .232), (-.101, .92, .35)]:
            rod((x, .99, z), (x, .99-d, z+.058), .089, '*ff6710', 6, .062)
            ball((x, .99-d, z+.057), .065, '*ff891a', 6, 4)
        for x, y, z in [(0, .332, 1.04), (-.116, .467, .99), (.129, .535, .925)]:
            ball((x, y, z), (.047, .079, .047), '*ffb71c', 6, 4)
        for x, y, z in [(-.377, 1.574, -.061), (.219, 1.824, -.405), (-.04, 1.687, -.31)]:
            gem(vec(x, y, z), .191, .063, '*ff621b', '*ffcd19')


def magnet():
    foot(1.064)
    with transform(rot=(-9, 0, 0)):
        # Cast horseshoe in alternating red and blue enamels
        for sign, tint in [(-1, 'd93226'), (1, '165bb8')]:
            for j in range(5):
                def p(k, r):
                    a = k*pi/10
                    return vec(sign*r*sin(a), .842-r*cos(a), -.206)
                panel(p(j, .386), p(j, .756), p(j+1, .756), p(j+1, .386), zz*.412, tint, tint)
            x = sign*.571
            box((x, 1.013, 0), (.37, .354, .414), tint)
            box((x, 1.211, 0), (.408, .096, .471), gold, bevel=.014)
            box((x, 1.369, 0), (.382, .258, .437), silver, bevel=.024)
            box((x, 1.51, 0), (.363, .043, .402), '*86fbff')
            box((x, 1.031, .22), (.198, .046, .034), white)
            if sign == -1:
                box((x, 1.031, .221), (.046, .188, .034), white)
        with joint('Arc'):
            for z, sz in [(0, 1.0), (.185, .72)]:
                bolt = [(-.57, 1.496, z), (-.342, 1.71*sz+.051, z), (.033, 1.49*sz+.051, z), (-.02, 1.794*sz+.051, z), (.46, 1.651*sz+.026, z), (.565, 1.501, z)]
                for a, b in zip(bolt, bolt[1:]):
                    rod(a, b, .055*sz, '*69efff', 5)


def shuriken():
    foot(.959)
    c = vec(0, .964, 0)
    u, v, n = mat(.166, .292)
    for s in both:
        beam(vec(s*.335, .13, -.221), c-n*.206, .144, blue)
        rod(vec(s*.356, .13, .024), vec(s*.797, .403, -.141), .119, edge, 5, .008)
    drum(c-.18*n, n, .197, .185, iron)
    with joint('Blade'):
        ring(c, .405, .054, '*66dfff', n, 12)
        for j in range(6):
            d = pt(u, v, j*tau/6+.169)
            q = np.cross(n, d)
            wing(c+q*.206, c+d*1.014+q*.173, c+n*.137+d*.351-q*.061, c-n*.138+d*.351-q*.061, '268ed5', '8dffff')
            wing(c-q*.109+d*.264, c+d*1.014+q*.173, c+n*.134+d*.349-q*.061, c-n*.127+d*.344-q*.061, '*95efff', '4095d1')
            for s in both:
                a = c+d*.534+q*.05
                b = c+d*.787+q*(s*.239+.094)
                wing(a+d*.115, b, a-d*.075+n*.091, a-d*.075-n*.091, '5ab4ff', '*c0ffff')
            rod(c+d*.694+q*.079, c+d*1.014+q*.173, .098, '*d1ffff', 4, 0)
        drum(c, n, .296, .302, '0e5589', 6)
        drum(c+.146*n, n, .242, .067, gold, 6)
        rod(c+.184*n, c+.383*n, .194, '*b0ffff', 6, 0)
        rod(c-.155*n, c-.315*n, .194, '*90faff', 6, 0)


def twins():
    foot(1.48)
    beam((-.861, .28, -.183), (.861, .28, -.183), .216, grain)
    for s in both:
        c = vec(s*.504, .855+s*.11, s*.091)
        u, v, n = frame = mat(s*.089+.241, .225)
        beam((s*.575, .289, -.183), c-n*.217, .231, iron)
        beam((s*.725, .316, -.183), c-n*.217, .101, gold)
        drum(c-n*.189, n, .168, .298, deep, 8)
        with joint('Saw' if s < 0 else 'Twin'):
            saw(c, .594, frame, 'ef812d' if s == 1 else silver, s, 8)


def gong():
    foot(1.17)
    # Bronze boss suspended from a joined oak frame
    for s in both:
        beam((s*.672, .296, 0), (s*.307, .102, 0), .173, iron)
        beam((s*.723, .219, 0), (s*.776, 1.63, 0), .146, grain)
        beam((s*.787, 1.295, 0), (s*.439, 1.641, 0), .09, oak)
        for y in (.297, 1.433):
            box((s*(.722+.034*y), y, 0), (.204, .171, .208), iron, bevel=.015)
            drum(vec(s*(.722+.034*y), y, .119), zz, .054, .03, gold, 6)
        rod((s*.322, 1.339, .099), (s*.431, 1.671, 0), .031, 'aa1d27', 6)
    box((0, 1.616, 0), (2.106, .151, .244), oak, bevel=.023)
    for s in both:
        box((s*.941, 1.616, 0), (.158, .191, .265), gold, bevel=.023)
        box((s*.449, 1.621, 0), (.108, .193, .263), 'b52625')
    with joint('Gong'):
        c = vec(0, .858, .08)
        drum(c, zz, .633, .124, copper, 16)
        ring(c, .569, .072, gold, zz, 16)
        rod(c+zz*.058, c+zz*.149, .524, 'd6872d', 16, .268)
        ring(c+zz*.133, .328, .032, sun, zz, 16)
        drum(c+zz*.171, zz, .251, .061, deep, 12)
        ball(c+zz*.203, (.186, .186, .078), gold, 10)
    # Curved arm and iron-shod scarlet beater
    beam((.413, .155, .095), (.701, .309, .581), .124, iron)
    drum(vec(.704, .313, .598), zz, .132, .137, gold, 8)
    with joint('Mallet'):
        rod((.695, .326, .611), (.281, .864, .652), .074, grain, 7)
        p = vec(.259, .871, .638)
        drum(p, zz, .18, .362, 'c52328', 10)
        for s in both:
            drum(p+zz*.157*s, zz, .184, .073, iron, 10)
            drum(p+zz*.199*s, zz, .13, .04, gold, 10)


def build(i):
    {66:launcher, 68:harpoon, 69:stone, 70:mine, 71:flytrap, 72:moon, 73:furnace,
     74:
         magnet, 75:
             shuriken, 76:
                 twins, 77:
                     gong}[i]()
