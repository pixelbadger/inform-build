#!/usr/bin/env python3
"""Replay a captured ANSI stream through a minimal terminal emulator.

usage: ansishot.py CAPTURE COLS ROWS OUTPREFIX [UPTO]

UPTO is a byte offset (default: whole stream), or a mark name from
CAPTURE.marks. Writes OUTPREFIX.txt (plain text of the screen) and, if
Pillow is installed, OUTPREFIX.png (8x16 px cells, half blocks drawn as
two pixels).
Handles CUP, ED, EL, SGR (attributes, 16-colour, truecolor) and UTF-8.
"""
import re, sys

cap, cols, rows, prefix = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
data = open(cap, 'rb').read()
upto = len(data)
if len(sys.argv) > 5:
    arg = sys.argv[5]
    if arg.isdigit():
        upto = int(arg)
    else:
        for line in open(cap + '.marks'):
            if line.split() and line.split()[0] == arg:
                upto = int(line.split()[1])
text = data[:upto].decode('utf-8', 'replace')

DEF_FG, DEF_BG = (204, 204, 204), (24, 24, 24)
PAL = [(0,0,0),(205,0,0),(0,205,0),(205,205,0),(0,0,238),(205,0,205),(0,205,205),(229,229,229),
       (127,127,127),(255,0,0),(0,255,0),(255,255,0),(92,92,255),(255,0,255),(0,255,255),(255,255,255)]
blank = lambda: [' ', None, None, 0]
grid = [[blank() for _ in range(cols)] for _ in range(rows)]
cx = cy = 0
fg = bg = None
attr = 0   # 1 bold 2 italic 4 under 8 reverse

csi = re.compile(r'\x1b\[([0-9;:?<=>]*)([@-~])')
i = 0
while i < len(text):
    ch = text[i]
    if ch == '\x1b':
        m = csi.match(text, i)
        if m:
            params, fin = m.group(1), m.group(2)
            i = m.end()
            if params.startswith('?'):
                continue
            nums = [int(p) if p else 0 for p in params.split(';')] if params else []
            if fin == 'H':
                cy = (nums[0] if nums and nums[0] else 1) - 1
                cx = (nums[1] if len(nums) > 1 and nums[1] else 1) - 1
            elif fin == 'J':
                if (nums[0] if nums else 0) == 2:
                    grid = [[blank() for _ in range(cols)] for _ in range(rows)]
            elif fin == 'K':
                for x in range(cx, cols):
                    grid[cy][x] = blank()
            elif fin == 'm':
                if not nums:
                    nums = [0]
                k = 0
                while k < len(nums):
                    n = nums[k]
                    if n == 0: fg = bg = None; attr = 0
                    elif n == 1: attr |= 1
                    elif n == 3: attr |= 2
                    elif n == 4: attr |= 4
                    elif n == 7: attr |= 8
                    elif n == 22: attr &= ~1
                    elif n == 23: attr &= ~2
                    elif n == 24: attr &= ~4
                    elif n == 27: attr &= ~8
                    elif 30 <= n <= 37: fg = PAL[n - 30]
                    elif 90 <= n <= 97: fg = PAL[n - 90 + 8]
                    elif 40 <= n <= 47: bg = PAL[n - 40]
                    elif 100 <= n <= 107: bg = PAL[n - 100 + 8]
                    elif n == 39: fg = None
                    elif n == 49: bg = None
                    elif n in (38, 48) and k + 4 < len(nums) + 0 and nums[k + 1] == 2:
                        col = tuple(nums[k + 2:k + 5])
                        if n == 38: fg = col
                        else: bg = col
                        k += 4
                    k += 1
            continue
        i += 1
        continue
    i += 1
    if ch == '\r': cx = 0; continue
    if ch == '\n': cy = min(cy + 1, rows - 1); continue
    if ch < ' ': continue
    if 0 <= cy < rows and 0 <= cx < cols:
        grid[cy][cx] = [ch, fg, bg, attr]
    cx += 1

with open(prefix + '.txt', 'w') as fh:
    for row in grid:
        fh.write(''.join(c[0] for c in row).rstrip() + '\n')

try:
    from PIL import Image, ImageDraw, ImageFont
except ImportError:
    print('wrote', prefix + '.txt', '(no PNG: Pillow is not installed)')
    sys.exit(0)

CW, CH = 8, 16
img = Image.new('RGB', (cols * CW, rows * CH), DEF_BG)
d = ImageDraw.Draw(img)
try:
    font = ImageFont.truetype('DejaVuSansMono.ttf', 13)
except OSError:
    font = ImageFont.load_default()
for y in range(rows):
    for x in range(cols):
        ch, f, b, at = grid[y][x]
        f = f or DEF_FG
        b = b or DEF_BG
        if at & 8:
            f, b = b, f
        x0, y0 = x * CW, y * CH
        d.rectangle([x0, y0, x0 + CW - 1, y0 + CH - 1], fill=b)
        if ch == '\u2580':
            d.rectangle([x0, y0, x0 + CW - 1, y0 + CH // 2 - 1], fill=f)
        elif ch == '\u2584':
            d.rectangle([x0, y0 + CH // 2, x0 + CW - 1, y0 + CH - 1], fill=f)
        elif ch == '\u2588':
            d.rectangle([x0, y0, x0 + CW - 1, y0 + CH - 1], fill=f)
        elif ch != ' ':
            d.text((x0, y0 + 1), ch, fill=f, font=font)
            if at & 4:
                d.line([x0, y0 + CH - 2, x0 + CW - 1, y0 + CH - 2], fill=f)
img.save(prefix + '.png')
print('wrote', prefix + '.png', prefix + '.txt')
