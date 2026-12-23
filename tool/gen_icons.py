#!/usr/bin/env python3
"""Gera os ícones do app (Android e Linux) a partir de assets/icons/icon_source.jpg.

Uso: python3 tool/gen_icons.py   (precisa do Pillow: pip install pillow)

Para trocar o ícone, substitua assets/icons/icon_source.jpg (quadrada, de
preferência 512 px ou mais) e rode de novo.
"""
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "assets" / "icons" / "icon_source.jpg"
RES = ROOT / "android" / "app" / "src" / "main" / "res"
LINUX_SIZES = (48, 64, 128, 256, 512)
CORNER = 0.20  # raio dos cantos arredondados (fração do lado)

# densidade -> (ícone clássico em px, camada adaptativa 108 dp em px)
ANDROID = {
    "mdpi": (48, 108),
    "hdpi": (72, 162),
    "xhdpi": (96, 216),
    "xxhdpi": (144, 324),
    "xxxhdpi": (192, 432),
}


def load() -> Image.Image:
    img = Image.open(SOURCE).convert("RGB")
    side = min(img.size)
    left, top = (img.width - side) // 2, (img.height - side) // 2
    return img.crop((left, top, left + side, top + side))


def rounded(img: Image.Image, size: int) -> Image.Image:
    """Quadrado com cantos arredondados e fundo transparente (suavizado)."""
    scale = 4
    big = img.resize((size * scale, size * scale), Image.LANCZOS).convert("RGBA")
    mask = Image.new("L", big.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, big.width - 1, big.height - 1), radius=int(big.width * CORNER), fill=255
    )
    big.putalpha(mask)
    return big.resize((size, size), Image.LANCZOS)


def adaptive_foreground(img: Image.Image, size: int) -> Image.Image:
    """Camada de 108 dp: a foto ocupa os 72 dp centrais (área sempre visível)."""
    inner = round(size * 72 / 108)
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    photo = img.resize((inner, inner), Image.LANCZOS).convert("RGBA")
    offset = (size - inner) // 2
    layer.paste(photo, (offset, offset))
    return layer


def main() -> None:
    src = load()

    for density, (legacy, layer) in ANDROID.items():
        folder = RES / f"mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)
        rounded(src, legacy).save(folder / "ic_launcher.png", optimize=True)
        adaptive_foreground(src, layer).save(
            folder / "ic_launcher_foreground.png", optimize=True
        )

    anydpi = RES / "mipmap-anydpi-v26"
    anydpi.mkdir(parents=True, exist_ok=True)
    (anydpi / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background"/>\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        "</adaptive-icon>\n",
        encoding="utf-8",
    )
    (RES / "values" / "ic_launcher_background.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<resources>\n"
        '    <color name="ic_launcher_background">#2B221D</color>\n'
        "</resources>\n",
        encoding="utf-8",
    )

    out = ROOT / "assets" / "icons"
    for size in LINUX_SIZES:
        rounded(src, size).save(out / f"auristen-{size}.png", optimize=True)

    print("Ícones gerados em", RES, "e", out)


if __name__ == "__main__":
    main()
