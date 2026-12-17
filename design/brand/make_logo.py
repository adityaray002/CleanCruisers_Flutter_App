"""CleanCruisers logo: the C is a road that comes to your door and ends in a gloss streak.

Run: python design/brand/make_logo.py design/brand assets/google_fonts/Manrope-ExtraBold.ttf assets/google_fonts/Manrope-SemiBold.ttf
Writes the SVGs here; png/ is rendered from them (see README.md).
"""
import os, sys
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.boundsPen import BoundsPen
OUT, FONT = sys.argv[1], sys.argv[2]
G, INK, W, GD = '#1DE874', '#0B0F10', '#FFFFFF', '#0A8A42'
SW = 84                      # road width
T, B, L, R = 100, 412, 72, 118
K = 0.72                     # corner fullness (squircle-ish)
XE = 348                     # both ends of the road are cut here
SL = 22                      # gentle slant of the cuts and the streak
GAP, SWK = 24, 60            # gap before the streak, streak width
X0 = L - SW / 2; X1 = XE + GAP + SWK + SL / 2
DX = 256 - (X0 + X1) / 2

def mark(c, bg, a, dash=True):
    top, bot = T - SW / 2, T + SW / 2
    c_ = R * K
    road = (f'<path d="M {XE-SL} {T} L {L+R} {T} C {L+R-c_} {T} {L} {T+R-c_} {L} {T+R} L {L} {B-R} '
            f'C {L} {B-R+c_} {L+R-c_} {B} {L+R} {B} L {XE-SL} {B}" fill="none" stroke="{c}" '
            f'stroke-width="{SW}" stroke-linejoin="round"/>')
    def cut(y0, y1):  # parallelogram that gives a road end its slanted cut
        return (f'<path fill="{c}" d="M {XE-SL-8} {y0} L {XE+SL/2} {y0} L {XE-SL/2} {y1} L {XE-SL-8} {y1} Z"/>')
    ends = cut(top, bot) + cut(B - SW / 2, B + SW / 2)
    x = XE + GAP
    streak = (f'<path fill="{a}" d="M {x+SL/2} {top} L {x+SL/2+SWK} {top} L {x-SL/2+SWK} {bot} '
              f'L {x-SL/2} {bot} Z"/>')
    lane = ''
    if dash:
        lane = (f'<path d="M {XE-34} {B} L {L+R} {B} C {L+R-c_} {B} {L} {B-R+c_} {L} {B-R} L {L} {T+R} '
                f'C {L} {T+R-c_} {L+R-c_} {T} {L+R} {T} L {XE-34} {T}" fill="none" stroke="{bg}" '
                f'stroke-width="15" stroke-dasharray="82 48" stroke-dashoffset="-30"/>')
    return f'<g transform="translate({DX:.1f} 0)">{road}{ends}{lane}{streak}</g>'

def svg(body, w=512, h=512):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">{body}</svg>\n'
def icon(bg, inner, sc=0.70):
    o = 256 * (1 - sc)
    return svg(f'<rect width="512" height="512" fill="{bg}"/><g transform="translate({o} {o}) scale({sc})">{inner}</g>')
def save(n, t): open(os.path.join(OUT, n), 'w', encoding='utf-8').write(t)

font = TTFont(FONT); gs = font.getGlyphSet(); cmap = font.getBestCmap()
upm = font['head'].unitsPerEm; hm = font['hmtx']; cap = font['OS/2'].sCapHeight
def bounds(g):
    p = BoundsPen(gs); gs[g].draw(p); return p.bounds
def word(text, x, size, color, idot=None):
    s = size / upm; ps = []; extra = ''
    for ch in text:
        g = cmap[ord(ch)]
        if ch == 'i' and idot and 0x131 in cmap:
            gi = cmap[0x131]; bi = bounds(g); bl = bounds(gi)
            pen = SVGPathPen(gs); gs[gi].draw(TransformPen(pen, (s, 0, 0, -s, x, 0))); ps.append(pen.getCommands())
            # the dot becomes a slanted gloss streak
            y0, y1 = -(bl[3] + (bi[3] - bl[3]) * 0.30) * s, -bi[3] * s
            x0, x1 = x + bi[0] * s, x + bi[2] * s
            sl = (y0 - y1) * SL / SW
            extra += (f'<path fill="{idot}" d="M {x0+sl/2:.1f} {y1:.1f} L {x1+sl/2:.1f} {y1:.1f} '
                      f'L {x1-sl/2:.1f} {y0:.1f} L {x0-sl/2:.1f} {y0:.1f} Z"/>')
        else:
            pen = SVGPathPen(gs); gs[g].draw(TransformPen(pen, (s, 0, 0, -s, x, 0))); ps.append(pen.getCommands())
        x += hm[g][0] * s - 0.01 * size
    return f'<path fill="{color}" d="{" ".join(ps)}"/>' + extra, x
def lockup(sym, a, b, dot, h=200):
    size = 112; ch = cap * size / upm; xt = h + 18
    w1, x1 = word('Clean', xt, size, a); w2, x2 = word('Cruisers', x1, size, b, idot=dot)
    return svg(f'<g transform="scale({h/512})">{sym}</g><g transform="translate(0 {h/2 + ch/2:.1f})">{w1}{w2}</g>', int(x2 + 10), h)


SEMI = TTFont(sys.argv[3]); sgs = SEMI.getGlyphSet(); scm = SEMI.getBestCmap(); shm = SEMI['hmtx']
def words(text, x, size, color):
    s = size / upm; ps = []
    for ch in text:
        g = scm[ord(ch)]; pen = SVGPathPen(sgs)
        sgs[g].draw(TransformPen(pen, (s, 0, 0, -s, x, 0))); ps.append(pen.getCommands())
        x += shm[g][0] * s + 0.02 * size
    return f'<path fill="{color}" d="{" ".join(ps)}"/>', x
def lockup_tag(sym, a, b, tag, h=220):
    size = 104; ch = cap * size / upm; xt = h + 18
    w1, x1 = word('Clean', xt, size, a); w2, x2 = word('Cruisers', x1, size, b)
    t1, x3 = words('CAR WASH AT YOUR DOORSTEP', xt + 4, 38, tag)
    width = int(max(x2, x3) + 10)
    return svg(f'<g transform="scale({h/512})">{sym}</g>'
               f'<g transform="translate(0 {h*0.50:.1f})">{w1}{w2}</g>'
               f'<g transform="translate(0 {h*0.50 + 62:.1f})">{t1}</g>', width, h)


os.makedirs(OUT, exist_ok=True)
MONO = '#14532D'
full = lambda c, bg, a: mark(c, bg, a)
simple = lambda c, bg, a: mark(c, bg, a, dash=False)
save('symbol.svg', svg(full(INK, W, G)))
save('symbol_simple.svg', svg(simple(INK, W, G)))
save('symbol_on_dark.svg', svg(full(W, INK, G)))
save('symbol_mono_ink.svg', svg(full(INK, W, INK)))
save('symbol_mono_white.svg', svg(full(W, MONO, W)))
save('app_icon_green.svg', icon(G, full(INK, G, W)))
save('app_icon_dark.svg', icon(INK, full(W, INK, G)))
# App icon, splash and in-app logo use the simple symbol (no lane marks), as big as the masks allow.
# The symbol's smallest enclosing circle (measured from a render): centre (273, 233.75), radius 258.
# Centring that circle, not the bounding box, lets it grow ~11% inside a round mask.
CX, CY, CR = 273, 233.75, 258
def in_circle(inner, r):  # symbol scaled so its enclosing circle has radius r, centred on the canvas
    s = r / CR
    return f'<g transform="translate({256 - CX*s:.1f} {256 - CY*s:.1f}) scale({s:.4f})">{inner}</g>'
def in_square(inner, s):  # bounding box centred, for square icons (iOS, legacy Android)
    bx, by = (49.5 + 462) / 2, (58 + 453.5) / 2
    return f'<g transform="translate({256 - bx*s:.1f} {256 - by*s:.1f}) scale({s})">{inner}</g>'
save('app_icon_small.svg', svg(f'<rect width="512" height="512" fill="{G}"/>' + in_circle(simple(INK, G, W), 200)))
save('app_icon_launcher.svg', svg(f'<rect width="512" height="512" fill="{G}"/>' + in_square(simple(INK, G, W), 0.86)))
# Android adaptive icon: transparent; the launcher shows a circle of radius ~171 (72 of 108 dp), the streak tip just stays inside it
save('app_icon_foreground.svg', svg(in_circle(simple(INK, G, W), 168)))
save('splash.svg', svg(in_square(simple(INK, W, G), 0.80)))
save('splash_android12.svg', svg(in_circle(simple(INK, W, G), 168)))
save('logo_horizontal.svg', lockup(full(INK, W, G), INK, GD, None))
save('logo_horizontal_on_dark.svg', lockup(full(W, INK, G), W, G, None))
save('logo_horizontal_mono_white.svg', lockup(full(W, MONO, W), W, W, None))
save('logo_tagline.svg', lockup_tag(full(INK, W, G), INK, GD, '#4B5563'))
save('logo_tagline_on_dark.svg', lockup_tag(full(W, INK, G), W, G, '#C9D1D9'))
save('logo_tagline_mono_white.svg', lockup_tag(full(W, MONO, W), W, W, W))
save('logo_tagline_simple.svg', lockup_tag(simple(INK, W, G), INK, GD, '#4B5563'))
save('logo_tagline_simple_on_dark.svg', lockup_tag(simple(W, INK, G), W, G, '#C9D1D9'))
save('logo_horizontal_simple.svg', lockup(simple(INK, W, G), INK, GD, None))
print('ok')
