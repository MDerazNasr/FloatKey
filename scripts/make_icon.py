#!/usr/bin/env python3
# Render the FloatKey master icon at 1024x1024 from spec values.
# Inputs: JetBrains Mono ExtraBold TTF in /tmp.
# Output: /Users/mderaznasr/conductor/workspaces/floatkey/shanghai/.context/icon.png

from PIL import Image, ImageDraw, ImageFont
from pathlib import Path

OUT = Path("/Users/mderaznasr/conductor/workspaces/floatkey/shanghai/.context/icon.png")
FONT = "/tmp/jbmono/fonts/ttf/JetBrainsMono-ExtraBold.ttf"

CANVAS = 1024
SHAPE = (47, 47, 47 + 930, 47 + 930)
RADIUS = 214
BG = "#08080B"
STROKE = "#505158"
STROKE_W = 18

LETTER = "f"
LETTER_COLOR = "#F4F4F5"
LETTER_BOUNDS = (356, 366, 312, 358)

UNDERLINE_BOUNDS = (354, 778, 316, 36)
UNDERLINE_RADIUS = 18
UNDERLINE_COLOR = "#60A2F9"

img = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
draw = ImageDraw.Draw(img)

# Rounded background.
draw.rounded_rectangle(SHAPE, radius=RADIUS, fill=BG, outline=STROKE, width=STROKE_W)

# Letter f: search for a font size whose visible glyph fits the spec bounds.
target_w, target_h = LETTER_BOUNDS[2], LETTER_BOUNDS[3]

def measure(font_size):
    f = ImageFont.truetype(FONT, font_size)
    bbox = f.getbbox(LETTER)
    return f, bbox

best_size = 200
for size in range(200, 800, 4):
    f, bbox = measure(size)
    w = bbox[2] - bbox[0]
    h = bbox[3] - bbox[1]
    if h >= target_h:
        best_size = size
        break

font, bbox = measure(best_size)
glyph_w = bbox[2] - bbox[0]
glyph_h = bbox[3] - bbox[1]
x = LETTER_BOUNDS[0] + (target_w - glyph_w) // 2 - bbox[0]
y = LETTER_BOUNDS[1] + (target_h - glyph_h) // 2 - bbox[1]
draw.text((x, y), LETTER, font=font, fill=LETTER_COLOR)

# Underline.
ux, uy, uw, uh = UNDERLINE_BOUNDS
draw.rounded_rectangle((ux, uy, ux + uw, uy + uh), radius=UNDERLINE_RADIUS, fill=UNDERLINE_COLOR)

OUT.parent.mkdir(parents=True, exist_ok=True)
img.save(OUT)
print(f"wrote {OUT} size={img.size}")
