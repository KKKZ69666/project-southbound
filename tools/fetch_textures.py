#!/usr/bin/env python3
"""Fetch the CC0 PBR texture sets used by MILESTONE 87 from ambientCG and copy
only the maps we use (albedo, OpenGL normal, roughness) into assets/textures/.

All ambientCG assets are released under CC0 1.0 (https://ambientcg.com/license).
Usage:  python3 tools/fetch_textures.py
"""
import io
import os
import shutil
import sys
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEST = os.path.join(ROOT, "assets", "textures")

# local name -> ambientCG asset id
SETS = {
    "asphalt": "Asphalt031",
    "sidewalk": "PavingStones136",
    "plaza": "PavingStones146",
    "concrete": "Concrete034",
    "concrete_worn": "Concrete031",
    "plaster": "Plaster001",
    "roof_tile": "RoofingTiles006",
    "roof_zinc": "CorrugatedSteel005",
    "grass": "Grass004",
    "dirt": "Ground037",
    "gravel": "Gravel043",
    "brick": "Bricks105",
    "wood": "PaintedWood007C",
    "metal": "Metal032",
    "rock": "Rock030",
    "tiles": "Tiles107",
    "bark": "Bark014",
    "facade_office": "Facade018A",
    "facade_tower": "Facade021A",
}
LEAF_SETS = {"leaf_source": "LeafSet010"}

MAPS = {"Color": "albedo", "NormalGL": "normal", "Roughness": "rough", "Opacity": "opacity"}


def fetch(asset_id: str, fmt: str) -> zipfile.ZipFile:
    url = f"https://ambientcg.com/get?file={asset_id}_1K-{fmt}.zip"
    req = urllib.request.Request(url, headers={"User-Agent": "milestone87-fetch/1.0"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return zipfile.ZipFile(io.BytesIO(r.read()))


def extract(name: str, asset_id: str, fmt: str, ext: str) -> None:
    out = os.path.join(DEST, name)
    os.makedirs(out, exist_ok=True)
    z = fetch(asset_id, fmt)
    for member in z.namelist():
        for key, local in MAPS.items():
            if member.endswith(f"_{key}.{ext}"):
                with z.open(member) as src, open(os.path.join(out, f"{local}.{ext}"), "wb") as dst:
                    shutil.copyfileobj(src, dst)
    with open(os.path.join(out, "SOURCE.txt"), "w") as f:
        f.write(f"ambientCG {asset_id} (1K-{fmt}) - CC0 1.0 - https://ambientcg.com/view?id={asset_id}\n")
    print("ok", name, asset_id)


def main() -> int:
    for name, aid in SETS.items():
        extract(name, aid, "JPG", "jpg")
    for name, aid in LEAF_SETS.items():
        extract(name, aid, "PNG", "png")
    return 0


if __name__ == "__main__":
    sys.exit(main())
