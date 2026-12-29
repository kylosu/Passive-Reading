"""Make the poster, preview and Workshop cover from in-game captures (needs Pillow).

    python tools/make-workshop-images.py --templates <GlobalTemplates checkout>

The captures in docs/images/workshop/source come from the DevTests batch `page-shots`.
"""
import argparse
import importlib.util
import subprocess
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
IMAGES = ROOT / "docs/images/workshop"
SOURCE = IMAGES / "source"
POSTER = ROOT / "Contents/mods/PassiveReading/42/poster.png"
ACCENT = "#4fe07a"  # close to the green of the game's messages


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

    (ROOT / "artifacts").mkdir(exist_ok=True)
    crop = "505,210,267,300"
    subprocess.run([sys.executable, tool, "--title", "Passive Reading", "--font", args.title_font,
                    "--accent", ACCENT, "--version", "B42",
                    "--before", SOURCE / "by-hand.png", "--before-crop", crop,
                    "--after", SOURCE / "passive.png", "--after-crop", crop,
                    "--output", IMAGES / "cover.png", "--tile", ROOT / "artifacts/preview-tile.png"], check=True)


if __name__ == "__main__":
    main()
