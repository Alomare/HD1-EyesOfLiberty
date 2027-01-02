"""Builds the render configs with the split-screen view: python tools/build_render.py

Writes res/render_config.bin (with the sky's clear fix, the same bytes Photo Mode ships) and
res/render_config_plain.bin (without it, for when the Sky option is off). The view, the marker the Lua looks
for and the bundle readers are in the tools of Enhanced Visuals, beside this repository (split_view.py).
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / "Client" / "EnhancedVisuals" / "tools"))
import split_view  # noqa: E402
import stingray  # noqa: E402

RES = HERE.parent / "res"
BUNDLE = "1a9c33dcd0301dfd"


def main():
    vanilla = stingray.find(BUNDLE, "render_config", int(BUNDLE, 16))
    for name, sky in (("render_config.bin", True), ("render_config_plain.bin", False)):
        data = split_view.build(vanilla, sky)
        (RES / name).write_bytes(data)
        print(name, len(vanilla), "->", len(data))


if __name__ == "__main__":
    main()
