"""Rebuild the 30 disc and bell models using Python 3 and NumPy.

Run python tools/prepare_forge_models.py to regenerate assets/forge/preview,
or add --out /path/to/check to compare without touching the imported models.
Use tools/bake_forge_icons.gd after Godot has imported any model changes.
"""
import argparse
from pathlib import Path

from forge_models.export import prepare


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    default = Path(__file__).resolve().parents[1] / "assets/forge/preview"
    parser.add_argument("--out", type=Path, default=default)
    args = parser.parse_args()
    args.out.mkdir(exist_ok=True, parents=True)
    for tower in range(66, 96):
        (args.out / f"{tower}.glb").write_bytes(prepare(tower))
