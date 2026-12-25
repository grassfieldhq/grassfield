#!/usr/bin/env python3
"""Grassfield mark "Horizon" (owner's choice of 2026-12-13): writes the two logo files on the 24-unit grid and the brand
kit's symbols and lockups, from one geometry.

  python3 -I branding/brandkit-proposal/build-horizon.py --check   exit 1 if a committed file differs (`just check-brand`)
  python3 -I branding/brandkit-proposal/build-horizon.py     rewrite branding/icons/symbolic/grassfield-logo{,-full}.svg,
      ui/Grassfield/Ui/mark/grassfield-mark-hills{,-optical}.svg and branding/brandkit-proposal/assets/*.svg
      (the PNG exports: rsvg-convert -w 1024, with Fraunces from ui/Grassfield/Ui/fonts visible to fontconfig)

The UI draws the mark with GrassfieldMark (ui/Grassfield/Ui/GrassfieldMark.qml): the hills from a hills-only file (its
viewBox the mark's width by the hills' height, so the baseline is its bottom edge) and the horizon line as a rounded
rectangle on whole device pixels at every size and scale; one static file cannot put the line on whole pixels at 16, 20, 30
and 40 px at once. Its proportions are the `mark.*` tokens of ui/tokens/tokens.json: `--check` also fails when they differ
from this geometry.

Horizon mark as one filled path (true holes, no background-coloured shapes), on the 24-unit grid.
Built on a 100-unit design grid: two bell-shaped hills (cubic Beziers), the mist cut = the front hill's right flank
offset outward by `mist` and continued straight below the baseline, the horizon line a fully rounded bar."""
import json
import math
import sys

def bez(p0,p1,p2,p3,n):
    out=[]
    for i in range(n+1):
        t=i/n; u=1-t
        out.append((u**3*p0[0]+3*u*u*t*p1[0]+3*u*t*t*p2[0]+t**3*p3[0], u**3*p0[1]+3*u*u*t*p1[1]+3*u*t*t*p2[1]+t**3*p3[1]))
    return out
def dbez(p0,p1,p2,p3,t):
    u=1-t
    return (3*u*u*(p1[0]-p0[0])+6*u*t*(p2[0]-p1[0])+3*t*t*(p3[0]-p2[0]), 3*u*u*(p1[1]-p0[1])+6*u*t*(p2[1]-p1[1])+3*t*t*(p3[1]-p2[1]))

def seg_inter(a,b,c,d):
    r=(b[0]-a[0],b[1]-a[1]); s=(d[0]-c[0],d[1]-c[1]); den=r[0]*s[1]-r[1]*s[0]
    if abs(den)<1e-12: return None
    t=((c[0]-a[0])*s[1]-(c[1]-a[1])*s[0])/den; u=((c[0]-a[0])*r[1]-(c[1]-a[1])*r[0])/den
    return (t,u) if 0<=t<=1 and 0<=u<=1 else None

GEOM={
 'full':dict(base=68, back=[((26,68),(42,66),(50,28),(68,28)),((68,28),(84,28),(88,64),(98,68))],
             front=[((2,68),(16,66),(20,42),(33,42)),((33,42),(45,42),(50,56),(58,68))], mist=3.5, line=(76,7)),
 'optical':dict(base=66, back=[((30,66),(44,64),(50,26),(68,26)),((68,26),(84,26),(88,62),(98,66))],
             front=[((2,66),(16,64),(20,40),(34,40)),((34,40),(46,40),(52,54),(60,66))], mist=8.5, line=(75,10)),
}
N=160
def shapes(g):
    base=g['base']; r=g['mist']
    front=[]
    for i,s in enumerate(g['front']): front+=bez(*s,N)[(1 if i else 0):]
    # offset of the right flank (front[1]) outward, then its straight continuation past the foot
    s=g['front'][1]; off=[]
    for i in range(N+1):
        t=i/N; p=bez(*s,N)[i]; d=dbez(*s,t)
        L=math.hypot(*d) or 1; n=(d[1]/L,-d[0]/L)      # right-hand normal = away from the hill
        off.append((p[0]+n[0]*r,p[1]+n[1]*r))
    d=dbez(*s,1); L=math.hypot(*d); d=(d[0]/L,d[1]/L)
    e=off[-1]; k=(base-e[1])/d[1]; P2=(e[0]+d[0]*k, base)   # where the cut meets the baseline
    off.append(P2)
    # back outline polyline, then where the cut enters it (first crossing from the peak side)
    back=[]
    for i,sg in enumerate(g['back']): back+=bez(*sg,N)[(1 if i else 0):]
    hit=None
    for i in range(len(off)-1):
        for j in range(len(back)-1):
            x=seg_inter(off[i],off[i+1],back[j],back[j+1])
            if x: hit=(i,j,x); break
        if hit: break
    i,j,(t,u)=hit
    P1=(off[i][0]+(off[i+1][0]-off[i][0])*t, off[i][1]+(off[i+1][1]-off[i][1])*t)
    visible=[P1]+back[j+1:]+[(back[-1][0],base),P2]+list(reversed(off[i+1:-1]))
    return front, visible
def bar(y,h,x0=2,x1=98):
    r=h/2; return (x0+r,y,x1-r,y+h,r)

def hills_path(kind, s, tx, ty):
    """The front hill and the visible part of the far hill, as path data (design grid scaled by s, moved by tx, ty)."""
    g=GEOM[kind]; front,vis=shapes(g)
    f=lambda p: f'{p[0]*s+tx:.3f} {p[1]*s+ty:.3f}'
    def poly(pts):
        out=[pts[0]]
        for p in pts[1:]:
            if math.hypot(p[0]-out[-1][0],p[1]-out[-1][1])*s>0.02: out.append(p)
        if math.hypot(out[-1][0]-out[0][0],out[-1][1]-out[0][1])*s<=0.02: out.pop()
        return 'M'+f(out[0])+'L'+' '.join(f(p) for p in out[1:])+'Z'
    return poly(front)+poly(vis)

def path(kind, s, tx, ty, line=None):
    """The mark as one path: the front hill, the visible part of the far hill, the horizon line. `line` (y0, y1), on the
    24 grid, replaces the design line with a bar on whole pixels (the optical version)."""
    g=GEOM[kind]
    y,h=g['line']
    xa=2*s+tx; xb=98*s+tx
    ya,yb=(line if line else (y*s+ty,(y+h)*s+ty))
    R=(yb-ya)/2
    barp=(f'M{xa+R:.3f} {ya:.3f}H{xb-R:.3f}A{R:.3f} {R:.3f} 0 0 1 {xb-R:.3f} {yb:.3f}'
          f'H{xa+R:.3f}A{R:.3f} {R:.3f} 0 0 1 {xa+R:.3f} {ya:.3f}Z')
    return hills_path(kind,s,tx,ty)+barp

# The two versions on the 24 grid (the design grid at S24): the hills' foot and the line (y0, y1).
S24=0.235
GRID24={
    # the hills' foot on y 13.5 and the line on 15..18: at 16 px a 2 px line on whole pixels, 1 px of mist above it
    'optical':dict(foot=13.5, line=(15,18)),
    # the hills' foot on y 15 and the line on 16.5..18: whole pixels at 32 and 64 px, the space above the line as thick
    # as the line
    'full':dict(foot=15, line=(16.5,18)),
}

def svg24(kind, fill='#000'):
    s=S24
    tx=(24-96*s)/2-2*s
    g=GRID24[kind]
    d=path(kind,s,tx,g['foot']-GEOM[kind]['base']*s,line=g['line'])
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="{fill}" d="{d}"/></svg>\n'


def hills_top(kind):
    """The highest point of the hills on the design grid (the far hill's summit)."""
    front,vis=shapes(GEOM[kind])
    return min(p[1] for p in front+vis)


def hills_svg(kind):
    """The hills alone, without the line (GrassfieldMark): one filled path of the two shapes on the design grid, its viewBox
    the mark's width (x 2 to 98) by the hills' height, so the baseline is the bottom edge. preserveAspectRatio="none": the
    component decodes it at whole device pixels in both directions and the baseline stays on the bottom row."""
    top=hills_top(kind)
    d=hills_path(kind, 1, -2, -top)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 {GEOM[kind]["base"]-top:g}" preserveAspectRatio="none">'
            f'<path fill="#000" d="{d}"/></svg>\n')


def mark_tokens():
    """The `mark.*` tokens GrassfieldMark draws with, as shares of the mark's width: the hills' height, the gap under them
    and the line's thickness of each version (the 24-grid files' proportions)."""
    out={}
    width=96*S24
    for kind in ('optical','full'):
        g=GRID24[kind]; y0,y1=g['line']
        out[f'{kind}Hills']=(GEOM[kind]['base']-hills_top(kind))/96
        out[f'{kind}Gap']=(y0-g['foot'])/width
        out[f'{kind}Line']=(y1-y0)/width
    return out

from pathlib import Path

INK, GREEN, WHITE = '#0C1A15', '#27723F', '#FFFFFF'   # color.brand.ink, color.brand.green (ui/tokens/tokens.json)
FONT = ('font-family="Fraunces, Georgia, serif" font-weight="600" '
        'style="font-variation-settings: \'opsz\' 36, \'SOFT\' 50, \'WONK\' 0"')


def kit():
    """The brand kit: the symbol alone (1000 units wide, centred) and the two lockups, the name in Fraunces SemiBold
    (ADR-0069), its baseline on the hills' baseline in the horizontal lockup."""
    out = {}
    s = 1000 / 96
    for n, c in (('black', INK), ('green', GREEN), ('white', WHITE)):
        out[f'symbol-{n}'] = ('-50 -50 1100 1100', f'<path fill="{c}" d="{path("full", s, -2 * s, 500 - 55.5 * s)}"/>')
    s = 430 / 96
    ty = 275 - 55.5 * s
    base = 68 * s + ty
    for n, c in (('black', INK), ('white', WHITE)):
        out[f'lockup-horizontal-{n}'] = ('0 0 1800 550', f'<path fill="{c}" d="{path("full", s, 70 - 2 * s, ty)}"/>'
                                         f'<text x="560" y="{base:.1f}" fill="{c}" {FONT} font-size="215" letter-spacing="-4">Grassfield</text>')
    s = 700 / 96
    ty = 420 - 55.5 * s
    for n, c in (('black', INK), ('white', WHITE)):
        out[f'lockup-stacked-{n}'] = ('0 0 1000 1280', f'<path fill="{c}" d="{path("full", s, 150 - 2 * s, ty)}"/>'
                                      f'<text x="500" y="905" text-anchor="middle" fill="{c}" {FONT} font-size="165" letter-spacing="-3">Grassfield</text>')
    return out


def outputs(root):
    out = {}
    for rel, kind in (('branding/icons/symbolic/grassfield-logo.svg', 'optical'),
                      ('branding/icons/symbolic/grassfield-logo-full.svg', 'full')):
        out[root / rel] = svg24(kind)
    for rel, kind in (('ui/Grassfield/Ui/mark/grassfield-mark-hills-optical.svg', 'optical'),
                      ('ui/Grassfield/Ui/mark/grassfield-mark-hills.svg', 'full')):
        out[root / rel] = hills_svg(kind)
    for name, (vb, body) in kit().items():
        out[root / 'branding/brandkit-proposal/assets' / f'{name}.svg'] = (
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}">{body}</svg>\n')
    return out


if __name__ == '__main__':
    root = Path(__file__).resolve().parents[2]
    check = sys.argv[1:] == ['--check']
    if sys.argv[1:] not in ([], ['--check']):
        sys.exit('usage: build-horizon.py [--check]')
    stale = []
    for path, text in outputs(root).items():
        if check:
            if not path.exists() or path.read_text() != text:
                stale.append(str(path.relative_to(root)))
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)
    tokens = json.loads((root / 'ui/tokens/tokens.json').read_text(encoding='utf-8')).get('mark', {})
    drift = []
    for name, value in mark_tokens().items():
        have = tokens.get(name, {}).get('value')
        if not isinstance(have, (int, float)) or abs(have - round(value, 4)) > 1e-9:
            drift.append(f'mark.{name} is {have}, the geometry gives {value:.4f}')
    if drift:
        print('build-horizon: the mark.* tokens of ui/tokens/tokens.json differ from the geometry; write its values (four '
              'decimals) and run python3 ui/tools/gen-tokens.py: ' + '; '.join(drift))
    if stale:
        print('build-horizon: the mark drifted from its geometry; run python3 -I '
              'branding/brandkit-proposal/build-horizon.py and re-export the PNGs: ' + ', '.join(stale))
    if stale or drift:
        sys.exit(1)
    print('build-horizon: ok' if check else 'build-horizon: written')
