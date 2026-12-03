#!/usr/bin/env python3
"""Generate the bitmap assets for the Lakshan DevStudio modern NSIS installer theme.

All bitmaps are rendered at 2x and committed; NSIS stretches them down in the
bitmap controls, so they stay crisp at 100-200% display scaling.
Matte color = the dialog background, so rounded corners blend exactly.

Run:  python3 gen_assets.py        (writes into ./assets)
Mock: python3 gen_assets.py --mock (also renders page previews into ./mock)
"""
import math, os, sys
from PIL import Image, ImageDraw, ImageFont

# --- palette (RGB) -----------------------------------------------------------
BG       = (11, 12, 16)      # near-black window ground
PANEL    = (17, 18, 23)      # raised surface
BORDER   = (42, 43, 52)      # hairline
FG       = (242, 242, 245)   # primary text
MUTED    = (154, 154, 163)   # secondary text
BLUE     = (10, 132, 255)    # primary action (system blue)
BLUE_D   = (0, 113, 227)     # pressed
ORANGE   = (255, 159, 10)    # accent (system orange)
GREEN    = (48, 209, 88)     # success check

S = 2  # supersample factor

def font(px, weight=400):
    f = ImageFont.truetype("/tmp/inter.ttf", px * S)
    f.set_variation_by_axes([14, weight])
    return f

def rounded(draw, box, r, fill=None, outline=None, width=1):
    draw.rounded_rectangle(box, radius=r * S, fill=fill, outline=outline, width=width * S)

def ctext(draw, cx, cy, txt, f, fill):
    b = draw.textbbox((0, 0), txt, font=f)
    w, h = b[2] - b[0], b[3] - b[1]
    draw.text((cx - w / 2 - b[0], cy - h / 2 - b[1]), txt, font=f, fill=fill)

def brandmark(size):
    """Two overlapping rounded squares: photo (blue) being copied (orange)."""
    im = Image.new("RGBA", (size * S, size * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    u = size * S
    # back tile (photo): blue outline with a tiny mountain + sun
    d.rounded_rectangle([u * .08, u * .08, u * .68, u * .68], radius=u * .14, fill=BLUE)
    d.ellipse([u * .20, u * .18, u * .30, u * .28], fill=(255, 255, 255))
    d.polygon([(u * .14, u * .60), (u * .34, u * .36), (u * .48, u * .52), (u * .56, u * .44), (u * .64, u * .60)], fill=(255, 255, 255))
    # front tile (copy arrow): orange
    d.rounded_rectangle([u * .34, u * .34, u * .92, u * .92], radius=u * .14, fill=ORANGE)
    d.line([u * .48, u * .63, u * .78, u * .63], fill=(20, 20, 24), width=int(u * .06))
    d.polygon([(u * .70, u * .55), (u * .82, u * .63), (u * .70, u * .71)], fill=(20, 20, 24))
    return im

def button(w, h, label, kind):
    """kind: primary | outline | ghost"""
    im = Image.new("RGB", (w * S, h * S), BG)
    d = ImageDraw.Draw(im)
    if kind == "primary":
        rounded(d, [0, 0, w * S - 1, h * S - 1], 9, fill=BLUE)
        ctext(d, w * S / 2, h * S / 2, label, font(15, 600), (255, 255, 255))
    elif kind == "outline":
        rounded(d, [0, 0, w * S - 1, h * S - 1], 9, fill=PANEL, outline=BORDER, width=1)
        ctext(d, w * S / 2, h * S / 2, label, font(15, 500), FG)
    else:  # ghost
        ctext(d, w * S / 2, h * S / 2, label, font(14, 500), MUTED)
    return im

def header(w, h):
    # brandmark only: the brand text is drawn at RUNTIME from LDS_BRAND
    # (ModernLDS.nsh), so adopting apps rebrand without regenerating assets.
    im = Image.new("RGB", (w * S, h * S), PANEL)
    d = ImageDraw.Draw(im)
    d.line([0, h * S - 1, w * S, h * S - 1], fill=BORDER, width=S)
    m = brandmark(int(h * 0.62))
    im.paste(m, (int(18 * S), int((h * S - m.height) / 2)), m)
    return im

def checkbadge(px):
    im = Image.new("RGBA", (px * S, px * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    u = px * S
    d.ellipse([0, 0, u - 1, u - 1], outline=GREEN, width=int(u * .07))
    d.line([u * .26, u * .52, u * .44, u * .70], fill=GREEN, width=int(u * .09), joint="curve")
    d.line([u * .44, u * .70, u * .76, u * .30], fill=GREEN, width=int(u * .09), joint="curve")
    return im

ASSETS = {
    "header.bmp":      lambda: header(688, 68),
    "btn-install.bmp": lambda: button(160, 44, "Install", "primary"),
    "btn-customize.bmp": lambda: button(160, 44, "Customize", "outline"),
    "btn-cancel.bmp":  lambda: button(120, 44, "Cancel", "ghost"),
    "btn-back.bmp":    lambda: button(120, 44, "< Back", "ghost"),
    "btn-browse.bmp":  lambda: button(104, 32, "Browse...", "outline"),
    "btn-close.bmp":   lambda: button(160, 44, "Close", "primary"),
    "btn-uninstall.bmp": lambda: button(160, 44, "Uninstall", "primary"),
    "check.bmp":       lambda: checkbadge(64).convert("RGB") if False else None,
}

def save(im, name):
    im = im.convert("RGB") if im.mode == "RGBA" else im
    # matte RGBA onto BG for clean rounded corners
    if im.mode == "RGBA":
        base = Image.new("RGB", im.size, BG)
        base.paste(im, (0, 0), im)
        im = base
    im.save(os.path.join("assets", name))
    print("asset", name, im.size)

def main():
    os.makedirs("assets", exist_ok=True)
    for name, fn in ASSETS.items():
        if name == "check.bmp":
            im = Image.new("RGB", (64 * S, 64 * S), BG)
            im.paste(checkbadge(64), (0, 0), checkbadge(64))
            save(im, name)
            continue
        save(fn(), name)
    if "--mock" in sys.argv:
        mock()

# --- local page mocks (design preview, not the installer) ---------------------
# page = 344x192 DU; assets are baked at 4 px/DU (2x of the 2 px/DU base).
U = 2 * S  # px per DU
MX = 24    # side margin (DU)
BTN_Y, BTN_H, BTN_W, BTN_G = 150, 22, 80, 60
HEAD_H = 34

def new_page():
    return Image.new("RGB", (344 * U, 192 * U), BG)

def put(page, name, xdu, ydu, wdu, hdu):
    im = Image.open(os.path.join("assets", name)).convert("RGB")
    im = im.resize((wdu * U, hdu * U), Image.LANCZOS)
    page.paste(im, (xdu * U, ydu * U))

def txt(d, xdu, ydu, s, f, fill, anchor=None, spacing=4):
    d.text((xdu * U, ydu * U), s, font=f, fill=fill, anchor=anchor, spacing=spacing)

def chips_row(d, chips, ydu):
    for label, col, cx in chips:
        f = font(9, 500)
        d.ellipse([(cx) * U, (ydu + 2) * U, (cx + 5) * U, (ydu + 7) * U], fill=col)
        d.text(((cx + 9) * U, (ydu + 4.5) * U), label, font=f, fill=FG, anchor="lm")

def arg(flag, default):
    return sys.argv[sys.argv.index(flag) + 1] if flag in sys.argv else default

APP  = arg("--app-name", "YourApp")
EXE  = arg("--exe", "YourApp.exe")
TAGL = arg("--tagline", "One-line description of your app.")
BRAND= arg("--brand", "LAKSHAN DEVSTUDIO")
CHIPS= arg("--chips", "First chip;Second chip;Third chip").split(";")

def brand_txt(d):
    # mirrors the runtime LDS_BRAND label in LDS_HEADER (35u, v-centred)
    d.text((35 * U, HEAD_H * U / 2), BRAND, font=font(11, 600), fill=MUTED, anchor="lm")

def mock():
    os.makedirs("mock", exist_ok=True)

    # Welcome (mirrors lds.welcome in ModernLDS.nsh)
    p = new_page(); d = ImageDraw.Draw(p)
    put(p, "header.bmp", 0, 0, 344, HEAD_H); brand_txt(d)
    txt(d, MX, 54, APP, font(22, 650), FG)
    txt(d, MX, 82, TAGL, font(10, 400), MUTED)
    cols = [BLUE, ORANGE, GREEN]
    chips_row(d, [(CHIPS[i], cols[i % 3], [25, 131, 241][i]) for i in range(min(3, len(CHIPS)))], 102)
    put(p, "btn-cancel.bmp", MX, BTN_Y, BTN_G, BTN_H)
    put(p, "btn-customize.bmp", 152, BTN_Y, BTN_W, BTN_H)
    put(p, "btn-install.bmp", 240, BTN_Y, BTN_W, BTN_H)
    p.save("mock/welcome.png")

    # Directory (lds.dir)
    p = new_page(); d = ImageDraw.Draw(p)
    put(p, "header.bmp", 0, 0, 344, HEAD_H); brand_txt(d)
    txt(d, MX, 54, "Choose where " + APP + " goes", font(18, 600), FG)
    txt(d, MX, 82, "Per-user install. No admin rights needed.", font(10, 400), MUTED)
    rounded(d, [24 * U, 102 * U, 260 * U, 118 * U], 3, fill=PANEL, outline=BORDER, width=1)
    txt(d, 28, 110, "C:\\Users\\you\\AppData\\Local\\Programs\\" + APP, font(9, 400), FG, anchor="lm")
    put(p, "btn-browse.bmp", 268, 102, 52, 16)
    put(p, "btn-back.bmp", 172, BTN_Y, BTN_G, BTN_H)
    put(p, "btn-install.bmp", 240, BTN_Y, BTN_W, BTN_H)
    p.save("mock/directory.png")

    # Installing (lds.instshow)
    p = new_page(); d = ImageDraw.Draw(p)
    put(p, "header.bmp", 0, 0, 344, HEAD_H); brand_txt(d)
    txt(d, MX, 52, "Extracting " + EXE, font(10, 400), FG)
    rounded(d, [24 * U, 72 * U, 320 * U, 80 * U], 3, fill=PANEL)
    rounded(d, [24 * U, 72 * U, 172 * U, 80 * U], 3, fill=BLUE)
    txt(d, MX, 92, "Installing: WebView2 Runtime (one time)", font(9, 400), MUTED)
    txt(d, MX, 106, "Copying: " + EXE, font(9, 400), MUTED)
    p.save("mock/installing.png")

    # Finish (lds.finish)
    p = new_page(); d = ImageDraw.Draw(p)
    put(p, "header.bmp", 0, 0, 344, HEAD_H); brand_txt(d)
    put(p, "check.bmp", 24, 54, 24, 24)
    txt(d, 56, 58, APP + " is installed", font(18, 600), FG)
    txt(d, 56, 84, "Open it from the Start menu or the desktop shortcut.", font(10, 400), MUTED)
    d.rectangle([24 * U, 116 * U, 30 * U, 122 * U], outline=MUTED, width=1 * S)
    d.line([25.5 * U, 119 * U, 27 * U, 121 * U], fill=GREEN, width=2 * S)
    d.line([27 * U, 121 * U, 29.5 * U, 116.5 * U], fill=GREEN, width=2 * S)
    txt(d, 34, 119, "Launch " + APP + " when I close", font(9, 400), FG, anchor="lm")
    put(p, "btn-close.bmp", 240, BTN_Y, BTN_W, BTN_H)
    p.save("mock/finish.png")

    # Uninstall confirm (un.ldsConfirm)
    p = new_page(); d = ImageDraw.Draw(p)
    put(p, "header.bmp", 0, 0, 344, HEAD_H); brand_txt(d)
    txt(d, MX, 54, "Remove " + APP + "?", font(18, 600), FG)
    txt(d, MX, 82, "The app and its shortcuts are removed. Your settings, logs and\ncopied files are never touched.", font(10, 400), MUTED, spacing=2 * S)
    put(p, "btn-cancel.bmp", 172, BTN_Y, BTN_G, BTN_H)
    put(p, "btn-uninstall.bmp", 240, BTN_Y, BTN_W, BTN_H)
    p.save("mock/uninstall.png")
    print("mock pages written to ./mock")

if __name__ == "__main__":
    main()
