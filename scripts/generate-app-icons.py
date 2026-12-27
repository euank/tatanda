#!/usr/bin/env python3
"""Render the app icons from logo.svg. Requires CairoSVG and Pillow."""

import io
import json
from pathlib import Path
import xml.etree.ElementTree as ET

import cairosvg
from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "App/Assets.xcassets/AppIcon.appiconset"


def render(svg: bytes, filename: str, mode: str) -> None:
    png = cairosvg.svg2png(bytestring=svg, output_width=1024, output_height=1024)
    with Image.open(io.BytesIO(png)) as image:
        image.convert(mode).save(CATALOG / filename)


def main() -> None:
    source = (ROOT / "logo.svg").read_bytes()
    CATALOG.mkdir(parents=True, exist_ok=True)
    # The default icon preserves the approved artwork and has no alpha channel.
    render(source, "AppIcon.png", "RGB")

    # iOS supplies the dark icon background. Preserve all foreground geometry.
    dark = ET.fromstring(source)
    background = next(child for child in dark if child.get("id") == "background")
    dark.remove(background)
    render(ET.tostring(dark), "AppIcon-Dark.png", "RGBA")

    common = {"idiom": "universal", "platform": "ios", "size": "1024x1024"}
    contents = {
        "images": [
            {**common, "filename": "AppIcon.png"},
            {
                **common,
                "filename": "AppIcon-Dark.png",
                "appearances": [{"appearance": "luminosity", "value": "dark"}],
            },
        ],
        "info": {"author": "xcode", "version": 1},
    }
    (CATALOG / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")


if __name__ == "__main__":
    main()
