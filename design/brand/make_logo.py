"""CleanCruisers logo: pin + car, as clean SVGs (no fonts needed: text is outlined)."""
import math, os, sys
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

# Run: python design/brand/make_logo.py design/brand assets/google_fonts/Manrope-ExtraBold.ttf
OUT = sys.argv[1]
FONT = sys.argv[2]
os.makedirs(OUT, exist_ok=True)

GREEN, INK, WHITE = '#1DE874', '#0B0F10', '#FFFFFF'

# ── Pin geometry (512 grid) ──────────────────────────────────────────────────
CX, CY, R = 256, 214, 176      # pin head
APEX = (256, 486)               # pin point
HOLE = 126                      # white disc


def pin_path():
    d = APEX[1] - CY
    a = math.acos(R / d)
    tx, ty = R * math.sin(a), R * math.cos(a)
    l = (CX - tx, CY + ty)
    r = (CX + tx, CY + ty)
    # round the tip a little
    ux, uy = (APEX[0] - r[0]), (APEX[1] - r[1])
    n = math.hypot(ux, uy)
    k = 16
    r2 = (APEX[0] - ux / n * k, APEX[1] - uy / n * k)
    l2 = (APEX[0] + ux / n * k, APEX[1] - uy / n * k)
    f = lambda p: f'{p[0]:.2f} {p[1]:.2f}'
    return (f'M {f(l)} A {R} {R} 0 1 1 {f(r)} L {f(r2)} '
            f'Q {APEX[0]} {APEX[1]} {f(l2)} Z')


def car(fill, cut):
    """Front view of a car in 3 ideas: cabin + body, windscreen, headlights."""
    # Fill more of the disc so the car reads at app-icon size; a little
    # lower than the centre so it sits optically in the middle.
    k = 1.14
    return f'''
  <g transform="translate({CX} {CY + 4}) scale({k}) translate(-256 -219)">
    <path fill="{fill}" d="M 207 158 Q 211 146 223 146 L 289 146 Q 301 146 305 158 L 320 202 L 192 202 Z"/>
    <rect fill="{fill}" x="170" y="194" width="172" height="78" rx="22"/>
    <rect fill="{fill}" x="182" y="250" width="34" height="42" rx="11"/>
    <rect fill="{fill}" x="296" y="250" width="34" height="42" rx="11"/>
    <path fill="{cut}" stroke="{cut}" stroke-width="10" stroke-linejoin="round"
          d="M 222 164 L 290 164 L 300 194 L 212 194 Z"/>
    <circle fill="{cut}" cx="203" cy="230" r="14"/>
    <circle fill="{cut}" cx="309" cy="230" r="14"/>
  </g>'''


def shine(color):
    # A gloss highlight on the ring, top-left: freshly polished.
    rr = (R + HOLE) / 2
    a1, a2 = math.radians(198), math.radians(236)
    p1 = (CX + rr * math.cos(a1), CY + rr * math.sin(a1))
    p2 = (CX + rr * math.cos(a2), CY + rr * math.sin(a2))
    return (f'<path d="M {p1[0]:.1f} {p1[1]:.1f} A {rr} {rr} 0 0 1 {p2[0]:.1f} {p2[1]:.1f}" '
            f'fill="none" stroke="{color}" stroke-width="13" stroke-linecap="round"/>')


def symbol(pin=INK, disc=WHITE, body=GREEN, gloss=WHITE):
    return f'''<path fill="{pin}" d="{pin_path()}"/>
  <circle fill="{disc}" cx="{CX}" cy="{CY}" r="{HOLE}"/>
  {shine(gloss)}
  {car(body, disc)}'''


def mono_symbol(color):
    """One colour: the disc and the car's details are holes, not white paint."""
    return f'''<defs><mask id="m" maskUnits="userSpaceOnUse" x="0" y="0" width="512" height="512">
    <rect width="512" height="512" fill="#000"/>
    <path fill="#fff" d="{pin_path()}"/>
    <circle fill="#000" cx="{CX}" cy="{CY}" r="{HOLE}"/>
    {shine('#000')}
    {car('#fff', '#000')}
  </mask></defs>
  <rect width="512" height="512" fill="{color}" mask="url(#m)"/>'''


def svg(body, w=512, h=512, vb=None):
    vb = vb or f'0 0 {w} {h}'
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" '
            f'viewBox="{vb}">\n  {body}\n</svg>\n')


def save(name, text):
    open(os.path.join(OUT, name), 'w', encoding='utf-8').write(text)


# Symbol
save('symbol.svg', svg(symbol()))
save('symbol_mono_ink.svg', svg(mono_symbol(INK)))
save('symbol_mono_white.svg', svg(mono_symbol(WHITE)))


def app_icon(bg, pin, scale=0.78):
    off = 256 * (1 - scale)
    return svg(f'''<rect width="512" height="512" rx="0" fill="{bg}"/>
  <g transform="translate({off:.1f} {off + 8:.1f}) scale({scale})">{symbol(pin=pin)}</g>''')


save('app_icon_green.svg', app_icon(GREEN, INK))
save('app_icon_dark.svg', app_icon(INK, GREEN))
# Android adaptive foreground: symbol inside the 66% safe zone.
save('app_icon_foreground.svg', svg(f'<g transform="translate(96 100) scale(0.625)">{symbol()}</g>'))

# ── Wordmark: Manrope ExtraBold, outlined ────────────────────────────────────
font = TTFont(FONT)
gs = font.getGlyphSet()
cmap = font.getBestCmap()
upm = font['head'].unitsPerEm
hmtx = font['hmtx']
cap = font['OS/2'].sCapHeight


def word(text, x0, size, color, track=-0.01):
    s = size / upm
    x = x0
    paths = []
    for ch in text:
        g = cmap[ord(ch)]
        pen = SVGPathPen(gs)
        gs[g].draw(TransformPen(pen, (s, 0, 0, -s, x, 0)))
        paths.append(pen.getCommands())
        x += hmtx[g][0] * s + track * size
    return f'<path fill="{color}" d="{" ".join(paths)}"/>', x


def lockup(clean, cruisers, sym_body, h_sym=200):
    size = 120
    cap_h = cap * size / upm
    gap = 34
    sym_scale = h_sym / 512
    x_text = h_sym * 0.78 + gap
    w1, x1 = word('Clean', x_text, size, clean)
    w2, x2 = word('Cruisers', x1, size, cruisers)
    width = x2 + 10
    base = h_sym / 2 + cap_h / 2  # text cap-height centred on the pin head
    head_c = CY * sym_scale
    base = head_c + cap_h / 2
    body = (f'<g transform="translate({-512 * sym_scale * 0.11:.1f} 0) scale({sym_scale:.4f})">{sym_body}</g>'
            f'<g transform="translate(0 {base:.1f})">{w1}{w2}</g>')
    return svg(body, w=int(width), h=h_sym)


save('logo_horizontal.svg', lockup(INK, '#12B85C', symbol()))
save('logo_horizontal_on_dark.svg', lockup(WHITE, GREEN, symbol(pin=GREEN, disc=WHITE)))
save('logo_horizontal_mono_white.svg', lockup(WHITE, WHITE, mono_symbol(WHITE).replace('id="m"', 'id="m2"').replace('#m)', '#m2)')))
print('ok', sorted(os.listdir(OUT)))
