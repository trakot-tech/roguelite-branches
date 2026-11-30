#!/usr/bin/env python3
"""Build the two Taille d'Eau TrueType fonts from their hand-drawn pixel grids."""

import argparse
import json
import struct
import unicodedata
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
FONTS = ROOT / "art/fonts"
BOARD = ROOT / "docs/controles/polices_planche.png"
NATIVE = 12
CELL = 100
ASCENT = 10
DESCENT = 2
FRENCH = "àâäçéèêëîïôöùûüÿæœ"
SYMBOLS = "«»’‘“”…–—·•×°←→↑↓✕○□△"
REQUIRED = "".join(map(chr, range(32, 127))) + FRENCH + FRENCH.upper() + SYMBOLS
# A non-breaking space uses a composite reference to the regular space.
ACCENTS = {
    "̀": ("#.", ".#"), "́": (".#", "#."),
    "̂": (".#.", "#.#"), "̈": ("#.#",),
}
ACCENT_GROUPS = {
    "̀": "àèù", "́": "é", "̂": "âêîôû", "̈": "äëïöüÿ",
}
EPOCH = 2082844800  # 1970-01-01 UTC in the TrueType epoch.


def read_grid(stem):
    glyphs = {}
    for line in (FONTS / "_sources" / (stem + ".txt")).read_text().splitlines():
        if not line or line.startswith("//"):
            continue
        char, top, drawing = line.split()
        rows = drawing.split("/")
        assert all(set(row) <= {".", "#"} for row in rows), line
        assert len({len(row) for row in rows}) == 1, line
        assert char not in glyphs, line
        glyphs[char] = {
            (x, int(top) - y) for y, row in enumerate(rows)
            for x, ink in enumerate(row) if ink == "#"
        }
    return glyphs


def glyph_grid(style):
    glyphs = read_grid("texte")
    if style == "titres":
        glyphs.update(read_grid("titres"))
    for mark, chars in ACCENT_GROUPS.items():
        drawing = ACCENTS[mark]
        for char in chars + chars.upper():
            base = unicodedata.normalize("NFD", char)[0]
            pixels = glyphs[base]
            if base == "i":
                pixels = {(x, y) for x, y in pixels if y <= 4}
            left = (max(x for x, _ in pixels) + 1 - len(drawing[0])) // 2
            top = max(y for _, y in pixels) + 1 + len(drawing)
            glyphs[char] = pixels | {
                (left + x, top - y) for y, row in enumerate(drawing)
                for x, ink in enumerate(row) if ink == "#"
            }
    for char in "cC":
        glyphs["ç" if char == "c" else "Ç"] = glyphs[char] | {(1, -1), (0, -2)}
    glyphs[" "] = set()
    glyphs["\0"] = glyphs["□"] | {(2, 3)}
    assert set(REQUIRED) <= glyphs.keys()
    assert all(pixels or ch == " " for ch, pixels in glyphs.items())
    return glyphs


def pack(fmt, *values):
    return struct.pack(">" + fmt, *values)


def bounds(pixels):
    if not pixels:
        return (0, 0, 0, 0)
    xs, ys = zip(*pixels)
    return min(xs), min(ys), max(xs) + 1, max(ys) + 1


def glyph_data(pixels):
    """One clockwise on-curve contour per filled pixel, without instructions."""
    if not pixels:
        return b""
    boxes = [v * CELL for v in bounds(pixels)]
    points = []
    for x, y in sorted(pixels):
        points.extend(((x, y), (x, y + 1), (x + 1, y + 1), (x + 1, y)))
    axes = []
    for axis in zip(*points):
        axes.append(b"".join(pack("h", (v - last) * CELL)
                             for v, last in zip(axis, (0,) + axis)))
    return (pack("5h", len(pixels), *boxes)
            + b"".join(pack("H", 4 * i + 3) for i in range(len(pixels)))
            + pack("H", 0) + b"\x01" * len(points) + b"".join(axes))


def advance(ch, pixels):
    return 2 if ch == " " else bounds(pixels)[2] - bounds(pixels)[0] + 1


def cmap_table(chars):
    # BMP format 4, one segment per character. NBSP maps to the same glyph as SPACE.
    indices = {ord(ch): i for i, ch in enumerate(chars) if ch != "\0"}
    indices[0xA0] = indices[32]
    indices[0xFFFF] = 0
    codes = sorted(indices)
    n = len(codes)
    power = 1 << (n.bit_length() - 1)
    values = lambda seq: pack(f"{n}H", *seq)
    subtable = (pack("7H", 4, 16 + 8 * n, 0, 2 * n, 2 * power,
                     power.bit_length() - 1, 2 * (n - power))
                + values(codes) + pack("H", 0) + values(codes)
                + values([(indices[c] - c) & 0xFFFF for c in codes])
                + bytes(2 * n))
    return pack("2H2HI2HI", 0, 2, 0, 3, 20, 3, 1, 20) + subtable


def names_table(style):
    family = "Taille d'Eau " + style.capitalize()
    names = {0: "Roguelite Branches — CC BY 4.0", 1: family, 2: "Regular",
             3: f"RogueliteBranches-TailleDEau-{style}-1.0",
             4: family, 5: "Version 1.0",
             6: "TailleDEau-" + style.capitalize(), 8: "Roguelite Branches",
             13: "Creative Commons Attribution 4.0 International",
             14: "https://creativecommons.org/licenses/by/4.0/"}
    records, strings = b"", b""
    for name_id, value in names.items():
        data = value.encode("utf-16-be")
        records += pack("6H", 3, 1, 0x409, name_id, len(data), len(strings))
        strings += data
    return pack("3H", 0, len(names), 6 + len(records)) + records + strings


def checksum(data):
    padded = data + bytes(-len(data) % 4)
    return sum(value for (value,) in struct.iter_unpack(">I", padded)) & 0xFFFFFFFF


def sfnt(tables):
    count = len(tables)
    power = 1 << (count.bit_length() - 1)
    directory = pack("I4H", 0x10000, count, power * 16,
                     power.bit_length() - 1, (count - power) * 16)
    offset = 12 + count * 16
    data = b""
    for tag, table in sorted(tables.items()):
        directory += pack("4s3I", tag.encode("ascii"), checksum(table), offset, len(table))
        if tag == "head":
            adjustment = offset + 8
        padded = table + bytes(-len(table) % 4)
        data += padded
        offset += len(padded)
    font = directory + data
    return (font[:adjustment] + pack("I", (0xB1B0AFBA - checksum(font)) & 0xFFFFFFFF)
            + font[adjustment + 4:])


def build_font(style):
    grids = glyph_grid(style)
    chars = sorted(grids)  # glyph zero is .notdef
    outlines, offsets, metrics = b"", [0], []
    for ch in chars:
        pixels = grids[ch]
        # Align the left ink edge to the origin, with a one-pixel right bearing.
        left = bounds(pixels)[0]
        raw = glyph_data({(x - left, y) for x, y in pixels})
        outlines += raw + bytes(-len(raw) % 4)
        offsets.append(len(outlines))
        metrics.append(advance(ch, pixels) * CELL)
    maximum = max(map(len, grids.values()))
    width = max(metrics) - CELL
    asc, desc = ASCENT * CELL, DESCENT * CELL
    assert all(bounds(p)[1] >= -DESCENT and bounds(p)[3] <= ASCENT for p in grids.values())
    return sfnt({
        "cmap": cmap_table(chars),
        "glyf": outlines,
        "head": pack("4I2H2Q4h2H3h", 0x10000, 0x10000, 0, 0x5F0F3CF5,
                     3, NATIVE * CELL, EPOCH, EPOCH, 0, -desc, width, asc,
                     0, NATIVE, 2, 1, 0),
        "hhea": pack("I3hH11hH", 0x10000, asc, -desc, 0, max(metrics),
                     0, CELL, width, 1, 0, 0, 0, 0, 0, 0, 0, len(chars)),
        "hmtx": b"".join(pack("Hh", metric, 0) for metric in metrics),
        "loca": pack(f"{len(offsets)}I", *offsets),
        "maxp": pack("I14H", 0x10000, len(chars), maximum * 4, maximum,
                     0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0),
        "name": names_table(style),
        "OS/2": (pack("Hh3H11h", 4, round(sum(metrics) / len(metrics)), 400, 5, 0,
                      650, 600, 0, 75, 650, 600, 0, 300, 100, 280, 0)
                 + bytes(10) + pack("4I4s3H3h2H2I2h3H", 0xF, 0, 0, 0,
                                     b"RGBR", 0xC0, 32, max(map(ord, chars)),
                                     asc, -desc, 0, asc, desc, 1, 0,
                                     500, 700, 0, 32, 1)),
        "post": pack("Iihh5I", 0x30000, 0, -100, 100, 0, 0, 0, 0, 0),
    })


def dialogue_lines():
    data = json.loads((ROOT / "data/narration/pnj.json").read_text())
    return [line for reply in data["repliques"] for box in reply["texte"]
            for line in box.splitlines()]


def board_image():
    lines = [
        "".join(map(chr, range(32, 65))),
        "ABCDEFGHIJKLMNOPQRSTUVWXYZ [\\]^_`",
        "abcdefghijklmnopqrstuvwxyz {|}~",
        FRENCH.upper(), FRENCH, SYMBOLS,
        dialogue_lines()[0], dialogue_lines()[1], "Sabreur PV 100/100",
    ]
    height = 14 + 2 * (3 * (NATIVE + 1) * (len(lines) + 1) + 16) + 6
    image = Image.new("RGB", (640, height), "#222123")
    draw = ImageDraw.Draw(image)
    y = 14
    for style in ("texte", "titres"):
        grids = glyph_grid(style)
        for scale in (1, 2):
            for line in [f"Taille d’Eau — {style} ×{scale}", *lines]:
                x = 16
                baseline = y + ASCENT * scale
                for char in line:
                    pixels = grids[char if char != "\u00a0" else " "]
                    left = bounds(pixels)[0]
                    for gx, gy in pixels:
                        px = x + (gx - left) * scale
                        py = baseline - (gy + 1) * scale
                        draw.rectangle((px, py, px + scale - 1, py + scale - 1), fill="#D8D0C0")
                    x += advance(char, pixels) * scale
                assert x <= image.width - 16, line
                y += (NATIVE + 1) * scale
            y += 8
    return image


def check_font(path, style):
    # FreeType independently opens the generated font and checks its ink and
    # advances. The byte comparison in --check validates the exact contours.
    grids = glyph_grid(style)
    for scale in (1, 2):
        font = ImageFont.truetype(path, NATIVE * scale)
        for char in REQUIRED:
            assert font.getlength(char) == advance(char, grids[char]) * scale, repr(char)
            assert (font.getmask(char, mode="1").getbbox() is None) == (char == " "), repr(char)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="check existing outputs without writing")
    args = parser.parse_args()
    for style in ("texte", "titres"):
        path = FONTS / f"taille_deau_{style}.ttf"
        expected = build_font(style)
        assert checksum(expected) == 0xB1B0AFBA
        if args.check:
            # The canonical encoding uses only four on-grid on-curve points per pixel.
            assert path.read_bytes() == expected, f"{path.name} doit être régénéré"
        else:
            path.write_bytes(expected)
        check_font(path, style)
    board = board_image()
    if args.check:
        with Image.open(BOARD) as saved:
            assert saved.size == board.size and saved.tobytes() == board.tobytes()
    else:
        board.save(BOARD)
    font = ImageFont.truetype(FONTS / "taille_deau_texte.ttf", NATIVE)
    lines = dialogue_lines()
    assert set("".join(lines)) <= set(REQUIRED) | {"\u00a0"}
    widest = max(lines, key=font.getlength)
    assert 2 * font.getlength(widest) + 4 < 550, widest
    print(f"{len(REQUIRED)} caractères par police. Dialogue maximal : "
          f"{font.getlength(widest):g} px à ×1 / {2 * font.getlength(widest):g} px à ×2.")
    print(widest)


if __name__ == "__main__":
    main()
