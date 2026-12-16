"""Cross-check the offline menu fallback against the actual Grin Pixel drawings."""
import re
from pathlib import Path

from artwork.build_font import letters


def test_pixel_labels():
    settings = (Path(__file__).parent / "GrinHits" / "Settings.lua").read_text(encoding="utf-8")
    glyphs = settings.split("local pixelGlyphs = {", 1)[1].split("\n}", 1)[0]
    runs = {c: list(map(int, v.split(","))) for c, v in re.findall(r"\['(.)'\]=\{([0-9,]+)\}", glyphs)}
    for title in ("Grin Pixel (Default)", "Same as Damage hitsplats"):
        width = 0
        for char in title:
            drawing = letters.get(char, "00").split()
            expected = {(x, y) for y, row in enumerate(drawing)
                        for x, ink in enumerate(row) if ink == "1"}
            advance, *rects = runs[char]
            assert advance == len(drawing[0]) + 1, char
            actual = set()
            for i in range(0, len(rects), 4):
                x, y, w, h = rects[i:i+4]
                actual.update((xx, yy) for xx in range(x, x+w) for yy in range(y, y+h))
            assert actual == expected, char
            width += advance
        assert (width - 1) * 1.66 < 184, title


if __name__ == "__main__":
    test_pixel_labels()
    print("PASS: both dropdown labels match the Grin Pixel glyphs")
