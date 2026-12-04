"""PROTOTYPE, throwaway: exports the Home Screen icon variants of ../home-screen-icon.html as PNGs and manifests.

Renders each variant at 1024 px with headless Chrome (the page's ?render= mode), then scales it down with Pillow.
Run from anywhere: python export_icons.py
"""
import json
import pathlib
import subprocess

from PIL import Image

HERE = pathlib.Path(__file__).resolve().parent
PAGE = HERE.parent / "home-screen-icon.html"
CHROME = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
VARIANTS = "ABCDE"
SIZES = [512, 192, 180, 32, 16]

for v in VARIANTS:
    big = HERE / f"_render-{v}.png"
    subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
                    "--default-background-color=00000000", f"--screenshot={big}", "--window-size=1024,1024",
                    f"{PAGE.as_uri()}?render={v}&px=1024"], check=True, capture_output=True)
    img = Image.open(big).convert("RGBA")
    for s in SIZES:
        img.resize((s, s), Image.LANCZOS).convert("RGB").save(HERE / f"icon-{v}-{s}.png", optimize=True)
    big.unlink()
    manifest = {
        "name": "Lars", "short_name": "Lars", "lang": "nl", "display": "standalone",
        "background_color": "#e6eef5", "theme_color": "#e6eef5",
        "icons": [
            {"src": f"icon-{v}-192.png", "sizes": "192x192", "type": "image/png", "purpose": "any"},
            {"src": f"icon-{v}-512.png", "sizes": "512x512", "type": "image/png", "purpose": "any"},
            {"src": f"icon-{v}-192.png", "sizes": "192x192", "type": "image/png", "purpose": "maskable"},
            {"src": f"icon-{v}-512.png", "sizes": "512x512", "type": "image/png", "purpose": "maskable"},
        ],
    }
    (HERE / f"manifest-{v}.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(v, "ok")
