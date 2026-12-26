"""Build the Frontier GLBs from named rigid joints in model coordinates."""
import json
import struct
from functools import lru_cache
from pathlib import Path

import numpy as np

from . import bells, discs, legends, second
from .kit import BRASS, DARK, GOLD, IRON, collect, joint, rod, transform


@lru_cache(maxsize=1)
def chassis():
    """Reuse the existing ballista post, then add a collar and spindle.

    The first 2,708 triangles match forge_parts.gd's cut for ballista #4.
    The live scene supplies the deck and the two illuminated fittings.
    """
    raw = (Path(__file__).resolve().parents[2] / "assets/forge/preview/4.glb").read_bytes()
    size = struct.unpack_from("<I", raw, 12)[0]
    source = json.loads(raw[20:20 + size])
    primitive = source["meshes"][0]["primitives"][0]

    def read(name):
        acc = source["accessors"][primitive["attributes"][name]]
        view = source["bufferViews"][acc["bufferView"]]
        assert "indices" not in primitive and "byteStride" not in view
        assert acc["type"] == "VEC3" and acc["componentType"] == 5126
        offset = 28 + size + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        return np.frombuffer(raw, "<f4", 2708 * 9, offset).reshape(-1, 3)

    post = np.hstack([read(k) for k in ("POSITION", "NORMAL", "COLOR_0")])
    with joint("Spindle"):
        for y, radius, height, paint in [
            (1.025, .245, .21, IRON), (1.085, .253, .066, BRASS), (1.175, .31, .05, DARK),
            (1.22, .335, .072, GOLD), (1.29, .34, .033, IRON), (.977, .315, .035, BRASS),
            (1.05, .318, .041, GOLD), (1.092, .303, .025, DARK),
        ]:
            rod((0, y, 0), (0, y + height, 0), radius, paint, 12)
    return np.vstack([post, collect()["Spindle"][0]])


def prepare(tower):
    meshes = {"Chassis": {0: chassis()}}
    if tower in (66, 67):
        scale = .91
    elif tower < 87:
        scale = .97
    elif tower < 94:
        scale = 1.055
    else:
        scale = 1.09
    with transform(scale=scale):
        if tower == 66 or 68 <= tower <= 77:
            discs.build(tower)
        elif tower == 67 or 78 <= tower <= 86:
            bells.build(tower)
        elif 87 <= tower <= 93:
            second.build(tower)
        elif tower in (94, 95):
            legends.build(tower)
        else:
            raise ValueError(f"Unknown tower number {tower}")
    head = collect()
    for surfaces in head.values():
        for vertices in surfaces.values():
            # Sculpted facing +Z, deployed aiming along -Z at spindle height.
            vertices[:, (0, 2, 3, 5)] *= -1
            vertices[:, 1] += 1.31
    meshes.update(head)
    return encode(tower, meshes)


def encode(tower, meshes):
    asset = dict(version="2.0", generator="Emberwatch | Atelier 30")
    materials = [dict(name="Enamel", pbrMetallicRoughness={"metallicFactor": 0, "roughnessFactor": .86})]
    out = dict(asset=asset, materials=materials, scene=0,
               scenes=[{"nodes": [0]}], nodes=[dict(name=f"Forge_{tower}", children=[])],
               meshes=[], accessors=[], bufferViews=[])
    if any(1 in surfaces for surfaces in meshes.values()):
        materials.append(dict(name="Runes", extensions={"KHR_materials_unlit": {}},
                              pbrMetallicRoughness={"metallicFactor": 0, "roughnessFactor": .9}))
        out["extensionsUsed"] = ["KHR_materials_unlit"]
    binary = bytearray()

    def attr(values, indices=False):
        data = values.astype("<u2" if indices else "<f4")
        index = len(out["accessors"])
        out["bufferViews"].append(dict(buffer=0, byteOffset=len(binary), byteLength=data.nbytes,
                                       target=34963 if indices else 34962))
        out["accessors"].append(dict(bufferView=index, componentType=5123 if indices else 5126,
                                     count=len(data), type="SCALAR" if indices else "VEC3",
                                     min=data.min(0).reshape(-1).tolist(), max=data.max(0).reshape(-1).tolist()))
        binary.extend(data.tobytes())
        binary.extend(b"\0" * (-len(binary) % 4))
        return index

    for name, surfaces in meshes.items():
        primitives = []
        for material, data in surfaces.items():
            vertices, indices = np.unique(data, axis=0, return_inverse=True)
            assert len(vertices) < 65536
            positions, normals, colors = np.hsplit(vertices, 3)
            attributes = dict(POSITION=attr(positions), NORMAL=attr(normals), COLOR_0=attr(colors))
            primitives.append(dict(attributes=attributes, material=material, indices=attr(indices.ravel(), True)))
        out["nodes"][0]["children"].append(len(out["nodes"]))
        out["nodes"].append(dict(name=name, mesh=len(out["meshes"])))
        out["meshes"].append(dict(name=name, primitives=primitives))
    out["buffers"] = [dict(byteLength=len(binary))]
    metadata = json.dumps(out, separators=(",", ":")).encode()
    metadata += b" " * (-len(metadata) % 4)
    header = struct.pack("<4sIII4s", b"glTF", 2, 28 + len(binary) + len(metadata), len(metadata), b"JSON")
    return header + metadata + struct.pack("<I4s", len(binary), b"BIN\0") + binary
