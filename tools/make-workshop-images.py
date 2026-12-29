"""Make the poster, preview and Workshop cover from in-game captures (needs Pillow).

    python tools/make-workshop-images.py --templates <GlobalTemplates checkout>

The captures in docs/images/workshop/source come from the DevTests batches `page-shots` (poster and preview)
and `cover-shots` (cover). book-icon.png there is the game's own Item_Book8 icon.
"""
import argparse
import importlib.util
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
IMAGES = ROOT / "docs/images/workshop"
SOURCE = IMAGES / "source"
POSTER = ROOT / "Contents/mods/PassiveReading/42/poster.png"
ACCENT = "#4fe07a"  # close to the green of the game's messages

TILE = (215, 121)  # the size of a Workshop browse tile


def add_book(cover, ink):
    """A large book and a half-full bar, because the game's own message is too small to read on a browse tile."""
    draw = ImageDraw.Draw(cover)
    left, top, right, bottom = 790, 462, 1110, 524
    draw.rectangle((left + 6, top + 8, right + 6, bottom + 8), fill=ink)
    draw.rectangle((left, top, right, bottom), fill=ink)
    draw.rectangle((left + 9, top + 9, right - 9, bottom - 9), fill=(70, 64, 58))
    draw.rectangle((left + 9, top + 9, (left + right) // 2, bottom - 9), fill=ACCENT)

    icon = Image.open(SOURCE / "book-icon.png").convert("RGBA")
    icon = icon.resize((icon.width * 6, icon.height * 6), Image.NEAREST)
    x, y = 1070, 330
    outline = [(dx, dy) for dx in (-7, 0, 7) for dy in (-7, 0, 7)]
    for dx, dy in outline + [(13, 15)]:  # the last is the shadow
        cover.paste(ink, (x + dx, y + dy), icon.getchannel("A"))
    cover.alpha_composite(icon, (x, y))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--templates", required=True, type=Path)
    parser.add_argument("--title-font", default="C:/Windows/Fonts/impact.ttf")
    args = parser.parse_args()
    tool = args.templates / "Steam/workshop-thumbnail.py"
    spec = importlib.util.spec_from_file_location("thumbnail", tool)
    lockup = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(lockup)

    capture = Image.open(SOURCE / "passive.png").convert("RGBA").crop((480, 235, 790, 545))
    poster = lockup.bottom_shade(capture.resize((1024, 1024), Image.LANCZOS), 720, 235)
    lockup.draw_title(poster, "PASSIVE READING", args.title_font, ACCENT, 1024 / 720)
    poster = poster.convert("RGB").resize((512, 512), Image.LANCZOS)
    poster.save(POSTER, optimize=True)
    # The game's uploader takes a 256 x 256 preview.
    poster.resize((256, 256), Image.LANCZOS).save(ROOT / "preview.png", optimize=True)

    cover_path = IMAGES / "cover.png"
    subprocess.run([sys.executable, tool, "--title", "Passive Reading", "--font", args.title_font,
                    "--accent", ACCENT, "--version", "B42",
                    "--before", SOURCE / "cover-chair.png", "--before-crop", "455,180,350,394",
                    "--after", SOURCE / "cover-fight.png", "--after-crop", "516,180,350,394",
                    "--output", cover_path], check=True)
    cover = Image.open(cover_path).convert("RGBA")
    add_book(cover, lockup.INK)
    cover = cover.convert("RGB")
    cover.save(cover_path, optimize=True)
    (ROOT / "artifacts").mkdir(exist_ok=True)
    cover.resize(TILE, Image.LANCZOS).save(ROOT / "artifacts/preview-tile.png")


if __name__ == "__main__":
    main()
