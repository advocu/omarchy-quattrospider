# Deck artwork

## Faces and table tile

The 52 card faces (`AC.png` … `KS.png`, with tens named `10C.png` … `10S.png`)
and `table.png` are Gavin Nugent's original MIT-licensed artwork from
Quattrolitaire (https://github.com/28allday/Quattrolitaire). Each face is an
art-deco illustration, a 400 × 560 PNG (256-colour palette) with transparent
rounded corners (5:7 aspect ratio). `table.png` is a 512 × 512 seamless
felt-overlay tile.

One-suit and two-suit Spider games reuse these same face files.

## Card back

`back.png` is the original card back made for the sibling plugin QuattroCell
by `tools/make-back.py` using Python 3 and Pillow with no source image, shared
here unchanged. It is a 400 × 560 RGBA PNG featuring an art-deco pattern of
geometric chevrons and fans with a central club motif in deep green and gold,
a thin gold inner frame, and transparent rounded corners (radius 17 px)
matching the face cards.

The upstream wallpaper-derived card back from Quattrolitaire is **not**
shipped in this repository.

Regenerate `back.png` with:

```bash
python3 tools/make-back.py
```

The script is deterministic: the same Pillow version gives the same file.

- `preview.png`: a screenshot of QuattroSpider itself (original work under this repo's MIT licence); the card art it shows is credited above.
