#!/usr/bin/env python3
"""Generate GestaltX-style minimalist AppIcon (1024x1024) and AppMark (256x256) for Facet."""
from PIL import Image, ImageDraw

BG = (242, 238, 228)
INK = (26, 26, 23)

S = 4096
img = Image.new("RGB", (S, S), BG)
d = ImageDraw.Draw(img)

stroke = 188
r_outer = 240
fw, fh = 2160, 1420
dx, dy = 220, 220
cx, cy = S // 2, S // 2

fx0 = cx - fw // 2 + dx // 2
fy0 = cy - fh // 2 + dy // 2
fx1 = fx0 + fw
fy1 = fy0 + fh

bx0 = fx0 - dx
by0 = fy0 - dy
bx1 = fx1 - dx
by1 = fy1 - dy

# Back card silhouette
d.rounded_rectangle([bx0, by0, bx1, by1], radius=r_outer, outline=INK, width=stroke)

# Clean gap separating front card from back card
gap = 104
d.rounded_rectangle(
    [fx0 - gap, fy0 - gap, fx1 + gap, fy1 + gap],
    radius=r_outer + gap // 2,
    fill=BG,
)

# Front card frame
d.rounded_rectangle([fx0, fy0, fx1, fy1], radius=r_outer, outline=INK, width=stroke)

# Inner chip & bar with generous breathing room
pad = stroke + 210
chip_w, chip_h = 340, 240
d.rounded_rectangle(
    [fx0 + pad, fy0 + pad, fx0 + pad + chip_w, fy0 + pad + chip_h],
    radius=72,
    fill=INK,
)

bar_w, bar_h = 840, 148
d.rounded_rectangle(
    [fx0 + pad, fy1 - pad - bar_h, fx0 + pad + bar_w, fy1 - pad],
    radius=bar_h // 2,
    fill=INK,
)

icon_1024 = img.resize((1024, 1024), Image.LANCZOS)
icon_1024.save("Sources/Assets.xcassets/AppIcon.appiconset/AppIcon.png", "PNG", optimize=True)

mark_256 = img.resize((256, 256), Image.LANCZOS)
mark_256.save("Sources/Assets.xcassets/AppMark.imageset/AppMark.png", "PNG", optimize=True)
print("Generated AppIcon (1024x1024) and AppMark (256x256)")
