"""Generate the 1024px opaque app icon from the upstream zlib mark geometry."""

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "ios/Zlib/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"

SIZE = 1024
SCALE = 24  # 40x40 mark units -> 960px; centred with a 32px bleed margin.
OFFSET = (SIZE - 40 * SCALE) // 2


def pt(x: float, y: float) -> tuple[int, int]:
    return (round(x * SCALE + OFFSET), round(y * SCALE + OFFSET))


def polygon(points: list[tuple[float, float]]) -> list[tuple[int, int]]:
    return [pt(x, y) for x, y in points]


def background() -> Image.Image:
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / (SIZE - 1)
    # Deep teal gradient with a soft glow behind the mark.
    top = np.array([10, 139, 124], dtype=np.float32)
    bottom = np.array([4, 78, 72], dtype=np.float32)
    t = np.clip(0.55 * y + 0.25 * x, 0, 1)[..., None]
    rgb = top * (1 - t) + bottom * t
    glow = np.exp(-(((x - 0.5) / 0.55) ** 2 + ((y - 0.42) / 0.55) ** 2))
    rgb += glow[..., None] * np.array([4, 20, 17], dtype=np.float32)
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


def main() -> None:
    icon = background()

    # The upstream mark: two mint bars and a white Z, on the brand tile.
    mint = [
        polygon([(8, 10), (29, 10), (24, 15), (8, 15)]),
        polygon([(32, 30), (11, 30), (16, 25), (32, 25)]),
    ]
    white = polygon([(23, 10), (32, 10), (32, 14), (17, 30), (8, 30), (8, 26)])

    shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    for shape in (*mint, white):
        sd.polygon(shape, fill=(0, 28, 25, 110))
    shadow = shadow.filter(ImageFilter.GaussianBlur(16))
    icon.alpha_composite(shadow, (0, 12))

    draw = ImageDraw.Draw(icon)
    for shape in mint:
        draw.polygon(shape, fill=(113, 225, 199, 255))
    draw.polygon(white, fill=(255, 255, 255, 255))

    OUT.parent.mkdir(parents=True, exist_ok=True)
    icon.convert("RGB").save(OUT, format="PNG", optimize=True)
    print(f"wrote {OUT} ({SIZE}x{SIZE}, RGB)")


if __name__ == "__main__":
    main()
