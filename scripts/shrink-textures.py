#!/usr/bin/env python3
"""Makes the painted textures inside .glb models smaller, so phones download less.

    python3 scripts/shrink-textures.py <in folder> <out folder> <longest side in pixels>

Meshy paints everything at 2048 x 2048, also a mug. 1024 is plenty for a pickaxe or a
backpack that the shop zooms in on, 512 for small things that villagers hold.
The shape of the model isn't touched. Needs Pillow.
"""

import io
import json
import struct
import sys
from pathlib import Path

from PIL import Image

JSON_CHUNK, BIN_CHUNK = 0x4E4F534A, 0x004E4942


def read(path):
    data = path.read_bytes()
    size = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20 : 20 + size]), data[20 + size + 8 :]


def write(path, doc, binary):
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    binary += b"\0" * (-len(binary) % 4)
    total = 12 + 8 + len(text) + 8 + len(binary)
    path.write_bytes(
        struct.pack("<4sII", b"glTF", 2, total)
        + struct.pack("<II", len(text), JSON_CHUNK)
        + text
        + struct.pack("<II", len(binary), BIN_CHUNK)
        + binary
    )


def shrink(data, longest):
    image = Image.open(io.BytesIO(data))
    if max(image.size) <= longest:
        return data
    kind = image.format
    small = image.copy()
    small.thumbnail((longest, longest), Image.Resampling.LANCZOS)
    out = io.BytesIO()
    small.save(out, kind, **({"quality": 92} if kind == "JPEG" else {}))
    return out.getvalue()


def convert(source, target, longest):
    doc, binary = read(source)
    pictures = {image["bufferView"] for image in doc.get("images", [])}
    out = bytearray()
    for number, view in enumerate(doc["bufferViews"]):
        start = view.get("byteOffset", 0)
        piece = binary[start : start + view["byteLength"]]
        if number in pictures:
            piece = shrink(piece, longest)
        out += b"\0" * (-len(out) % 4)
        view["byteOffset"], view["byteLength"] = len(out), len(piece)
        out += piece
    doc["buffers"][0]["byteLength"] = len(out)
    write(target, doc, bytes(out))


def main():
    source, target, longest = Path(sys.argv[1]), Path(sys.argv[2]), int(sys.argv[3])
    target.mkdir(parents=True, exist_ok=True)
    for path in sorted(source.glob("*.glb")):
        convert(path, target / path.name, longest)
        print(f"{path.name}: {path.stat().st_size // 1024} KB -> {(target / path.name).stat().st_size // 1024} KB")


main()
