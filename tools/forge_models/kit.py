"""Flat-shaded mesh primitives. Hex paints prefixed with * are unlit."""
from contextlib import contextmanager
from functools import lru_cache
from math import cos, pi, radians, sin, tau

import numpy as np


GOLD = "ffba46"
BRASS = "d57a23"
IRON = "31435a"
DARK = "182338"
SILVER = "bbdfeb"
IVORY = "fff1be"
PURPLE = "9a49ea"
_m = np.eye(4)
_faces = {}
_part = "Head"


@contextmanager
def joint(name):
    """Accumulate the enclosed objects into one rigid, named mesh."""
    global _part
    old = _part
    _part = name
    try:
        yield
    finally:
        _part = old


def _rotation(rot):
    x, y, z = map(radians, rot)
    a, b, c = cos(x), cos(y), cos(z)
    d, e, f = sin(x), sin(y), sin(z)
    return np.array([[c*b, c*e*d-f*a, c*e*a+f*d], [f*b, f*e*d+c*a, f*e*a-c*d], [-e, b*d, b*a]])


@contextmanager
def transform(pos=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    global _m
    old = _m
    t = np.eye(4)
    t[:3, :3] = _rotation(rot)*np.asarray(scale)
    t[:3, 3] = pos
    _m = old @ t
    try:
        yield
    finally:
        _m = old


def _v(a):
    a = np.asarray(a, dtype=float)
    return a / max(1e-12, np.linalg.norm(a))


def _basis(axis):
    w = _v(axis)
    u = _v(np.cross((0, 1, 0) if abs(w[1]) < .98 else (0, 0, 1), w))
    return u, np.cross(w, u)


def _polys(polys, c):
    data = []
    for p in polys:
        for i in range(1, len(p)-1):
            data.append([p[0], p[i], p[i+1]])
    if not data:
        return
    t = np.array(data) @ _m[:3, :3].T+_m[:3, 3]
    if np.linalg.det(_m[:3, :3]) < 0:
        t = t[:, ::-1]
    _faces.setdefault(_part, []).append((t, c))


def tri(a, b, c, color):
    _polys([[a, b, c], [c, b, a]], color)


def _bridge(a, b):
    return [[a[i-1], a[i], b[i], b[i-1]] for i in range(len(a))]


def _circle(p, r, u, v, n):
    t = (np.arange(n)*tau/n)[:, None]
    return np.asarray(p)+r*(np.cos(t)*u+np.sin(t)*v)


def rod(a, b, r, color, n=10, r2=None):
    u, v = _basis(np.subtract(b, a))
    lo = _circle(a, r, u, v, n)
    hi = _circle(b, r if r2 is None else r2, u, v, n)
    _polys(_bridge(lo, hi)+[lo[::-1], hi], color)


def beam(a, b, width, color, depth=None):
    u, v = _basis(np.subtract(b, a))
    x = u*width*.5
    y = v*(depth if depth is not None else width)*.5
    rim = np.array([-x-y, x-y, x+y, -x+y])
    lo = rim+a
    hi = rim+b
    _polys(_bridge(lo, hi)+[lo[::-1], hi], color)


def box(center, size, color, rot=(0, 0, 0), bevel=0):
    a, b, c = np.array(size)*.5
    f = min(bevel, .85*min(a, b, c))
    def corners(d, z):
        x = a-d
        y = b-d
        t = f-d*.54
        return [(x-t, y, z), (-x+t, y, z), (-x, y-t, z), (-x, -y+t, z), (-x+t, -y, z), (x-t, -y, z), (x, -y+t, z), (x, y-t, z)]
    loops = [corners(f, -c), corners(0, -c+f), corners(0, c-f), corners(f, c)] if f > 0 else [corners(0, -c)[::2], corners(0, c)[::2]]
    polys = [loops[0][::-1], loops[-1]]
    for l, h in zip(loops, loops[1:]):
        polys.extend(_bridge(l, h))
    with transform(center, rot):
        _polys(polys, color)


def ball(center, radii, color, n=10, rings=5, rot=(0, 0, 0)):
    with transform(center, rot, radii):
        polys = []
        for i in range(rings+1):
            t = pi*(i/rings-.5)
            loop = _circle((0, sin(t), 0), cos(t), np.array([1, 0, 0]), np.array([0, 0, -1]), n)
            if i:
                polys += _bridge(last, loop)
            last = loop
        _polys(polys, color)


def ring(center, radius, tube, color, axis=(0, 0, 1), n=16, sides=6):
    u, v = _basis(axis)
    w = _v(axis)
    polys = []
    for i in range(n+1):
        a = tau*i/n
        q = u*cos(a)+v*sin(a)
        loop = _circle(np.array(center)+q*radius, tube, q, -w, sides)
        if i:
            polys += _bridge(last, loop)
        last = loop
    _polys(polys, color)


def _cross(a, b, c):
    return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])


def plate(points, z, depth, color):
    p = [tuple(x) for x in points]
    if p[0] == p[-1]:
        p.pop()
    if sum(_cross((0, 0), p[i-1], p[i]) for i in range(len(p))) < 0:
        p.reverse()
    lo = [(x, y, z-depth*.5) for x, y in p]
    hi = [(x, y, z+depth*.5) for x, y in p]
    polys = _bridge(lo, hi)
    rem = list(range(len(p)))
    while len(rem) > 2:
        for i, b in enumerate(rem):
            a, c = rem[i-1], rem[(i+1)%len(rem)]
            if _cross(p[a], p[b], p[c]) < 1e-9:
                continue
            if any(min(_cross(p[a], p[b], p[j]), _cross(p[b], p[c], p[j]), _cross(p[c], p[a], p[j])) >= -1e-10 for j in rem if j not in (a, b, c)):
                continue
            break
        else:
            i = 1
            a, b, c = rem[:3]
        polys.extend([[hi[a], hi[b], hi[c]], [lo[c], lo[b], lo[a]]])
        rem.pop(i)
    _polys(polys, color)


@lru_cache(None)
def _linear(h):
    x = np.array(list(bytes.fromhex(h.lstrip('*#'))))/255
    return np.where(x <= .04045, x/12.92, ((x+.055)/1.055)**2.4)


def collect():
    """Group opaque and glowing faces, retaining source triangle order."""
    meshes = {}
    for material in (0, 1):
        for name, faces in _faces.items():
            batch = [(p, c) for p, c in faces if c.startswith("*") == material]
            if not batch:
                continue
            points = np.concatenate([p for p, _ in batch])
            paints = np.repeat([_linear(c) for _, c in batch], [len(p) for p, _ in batch], axis=0)
            normals = np.cross(points[:, 1] - points[:, 0], points[:, 2] - points[:, 0])
            lengths = np.linalg.norm(normals, axis=1)
            keep = lengths > 1e-8
            unit = normals[keep] / lengths[keep, None]
            data = np.column_stack((points[keep].reshape(-1, 3), unit.repeat(3, axis=0), paints[keep].repeat(3, axis=0)))
            meshes.setdefault(name, {})[material] = data.astype("<f4")
    _faces.clear()
    return meshes
