"""Rasteriza el SVG original y actualiza los catálogos nativos de íconos.

Requiere Pillow, Playwright y Microsoft Edge. Ejecutar desde mobile_flutter:
    python tool/generate_brand_icons.py
No necesita internet ni modifica los modelos de identificación.
"""
import json
from pathlib import Path

from PIL import Image
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
BRAND = ROOT / 'assets/brand'


def save_png(image, path, size):
    path.parent.mkdir(parents=True, exist_ok=True)
    image.resize((size, size), Image.Resampling.LANCZOS).save(path)


def main():
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(channel='msedge', headless=True)
        page = browser.new_page(viewport={'width': 1024, 'height': 1024}, device_scale_factor=1)
        svg = (BRAND / 'launcher.svg').read_text(encoding='utf-8')
        page.set_content('<html><body style="margin:0">' + svg + '</body></html>')
        page.locator('svg').screenshot(path=str(BRAND / 'launcher.png'))
        browser.close()
    image = Image.open(BRAND / 'launcher.png').convert('RGB')
    for density, size in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
        save_png(image, ROOT / f'android/app/src/main/res/mipmap-{density}/ic_launcher.png', size)
    for platform in ['ios', 'macos']:
        directory = ROOT / f'{platform}/Runner/Assets.xcassets/AppIcon.appiconset'
        manifest = json.loads((directory / 'Contents.json').read_text(encoding='utf-8'))
        for item in manifest['images']:
            size = round(float(item['size'].split('x')[0]) * float(item['scale'].removesuffix('x')))
            save_png(image, directory / item['filename'], size)
    for name, size in {'Icon-192.png': 192, 'Icon-512.png': 512,
                       'Icon-maskable-192.png': 192, 'Icon-maskable-512.png': 512}.items():
        save_png(image, ROOT / 'web/icons' / name, size)
    save_png(image, ROOT / 'web/favicon.png', 32)
    image.save(ROOT / 'windows/runner/resources/app_icon.ico', format='ICO',
               sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    print('Íconos generados: Android, iOS, macOS, Windows y web.')


if __name__ == '__main__':
    main()
