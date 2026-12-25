"""Fill the flat Frontier clearing with short tufts, keeping the outer meadow intact."""
from pathlib import Path
import json
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets/meadow"
EDGE = 14.95  # Boundary of the original meadow bake.


def fill_camp(points, field, grid):
    outer = points[np.max(np.abs(points[:, [0, 2]]), axis=1) >= EDGE]
    limit = grid["meta"]["limit"]
    ground = np.asarray(grid["ground"]).reshape(2 * limit + 1, -1)
    rng = np.random.default_rng(21608)
    tufts = []
    for row, z in enumerate(np.arange(-14.55, EDGE, .97)):
        for x in np.arange(-14.55, EDGE, .97):
            px = x + (row % 2) * .46 + rng.uniform(-.31, .31)
            pz = z + rng.uniform(-.31, .31)
            if max(abs(px), abs(pz)) >= EDGE or px * px + pz * pz < 5.2 ** 2:
                continue
            # R is deliberately empty in the old fort yard. G and B still
            # describe the authored paths and water, including the side trails.
            u, v = ((np.array([px, pz]) + limit) * len(field) / (2 * limit)).astype(int)
            _, road, wet = field[v, u]
            if road < .354 or wet > .03:
                continue
            patch = .5 + .24 * np.cos(px * .87 + pz * .38) + .21 * np.sin(pz * 1.21 - px * .32)
            if rng.random() > .53 + patch * .49:
                continue
            # Keep construction lines readable and let the existing wind move the tips.
            size = rng.uniform(.58, .86) * (.77 + .23 * min(1., (road - .35) * 5))
            angle = .43 * np.sin(pz * .11) + .34 * np.sin(px * .2) + rng.uniform(-1.25, 1.25)
            y = ground[round(pz) + limit, round(px) + limit]
            tufts.append([px, y, pz, angle, size])
    return np.concatenate([outer, np.asarray(tufts, dtype="<f4")])


if __name__ == "__main__":
    path = ASSETS / "frontier-tufts.resbin"
    previous = np.fromfile(path, dtype="<f4").reshape(-1, 5)
    coverage = np.asarray(Image.open(ASSETS / "frontier-coverage.png")) / 255
    data = json.loads((ROOT / "data/frontier-live.json").read_text(encoding="utf-8"))
    result = fill_camp(previous, coverage, data)
    path.write_bytes(result.tobytes())
    print(len(result), "Frontier tufts")
