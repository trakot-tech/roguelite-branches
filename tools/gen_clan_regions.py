"""Crée les masques de régions des planches V1 sans modifier les sprites."""
from pathlib import Path

from PIL import Image

from gen_sprites import M, S

ROOT = Path(__file__).resolve().parents[1]
SKIN = (255, 0, 0, 255)
HAIR = (0, 255, 0, 255)
CLOTH = (0, 0, 255, 255)
ACCENT = (255, 255, 0, 255)
TRANSPARENT = (0, 0, 0, 0)
REGIONS = {
    "sabreur": (S, {
        SKIN: ("skin", "skin_d"),
        HAIR: ("hair", "hair_l"),
        CLOTH: ("tun_d", "tun_m", "tun_l"),
        ACCENT: ("band", "band_d", "buckle"),
    }),
    "mage": (M, {
        SKIN: ("skin", "skin_d"),
        HAIR: ("hair",),
        CLOTH: ("robe_d", "robe_m", "robe_l", "hood_d", "hood_m"),
        ACCENT: ("rim", "trim", "book", "book_l"),
    }),
}


def main():
    for clan, (palette, groups) in REGIONS.items():
        path = ROOT / "art" / "heroes" / clan / f"{clan}_sheet"
        colors = {palette[key]: region for region, keys in groups.items() for key in keys}
        with Image.open(path.with_suffix(".png")) as source:
            sprite = source.convert("RGBA")
            mask = Image.new("RGBA", sprite.size)
            mask.putdata([
                colors.get((r, g, b), TRANSPARENT) if alpha else TRANSPARENT
                for r, g, b, alpha in sprite.getdata()
            ])
            mask.save(path.with_name(path.name + "_regions.png"))


if __name__ == "__main__":
    main()
