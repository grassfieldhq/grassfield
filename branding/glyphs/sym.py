"""Grassfield Glyphs: reads drawings/*.txt and draws each symbol. A symbol is `name|part;part;…`, or `name|=other` with mx, my (turned left to right, top to
bottom), slash, badge+ or badge! after it. A part is a layer digit, flags, [r radius], then a path or @shape (@c circle, @r rounded rectangle, @d and @D diamonds, @g gear,
@+ and @x signs, @L a letter of Grassfield Sans).
flags: f fills in the filled form, k is cut out of the fill, s always solid, o outline form only, F filled form only, q z a which free ends stay square (both, the last,
the first), b behind the forms before it, h and e are for the cuts of the filled form"""
import re,math,glob,numpy as np,os
from eng import *
from letter import letter
H=os.path.dirname(os.path.abspath(__file__))
K4=.5523
def diamond(x,y,r,b=.10):
    P=[(x+r,y),(x,y+r),(x-r,y),(x,y-r)];o=[]
    for i in range(4):
        a,c=np.array(P[i],float),np.array(P[(i+1)%4],float);m=(a+c)/2-np.array([x,y]);m=m*b*2;o.append([a,a+(c-a)/3+m*.66,c-(c-a)/3+m*.66,c])
    return [(o,True)]
def circle(x,y,r):
    P=[(x,y-r),(x+r,y),(x,y+r),(x-r,y)];o=[]
    for i in range(4):o+=arc(P[i],r,r,0,0,1,P[(i+1)%4])
    return [(o,True)]
def rrect(x,y,w,h,r):
    """rounded rectangle whose corner starts early and turns late"""
    r=min(r*1.22,w/2,h/2);k=.62;o=[];C=[(x+w,y,1,0,0,1),(x+w,y+h,0,1,-1,0),(x,y+h,-1,0,0,-1),(x,y,0,-1,1,0)];s=np.array([x+r,y],float);p=s
    for cx,cy,ux,uy,vx,vy in C:
        c=np.array([cx,cy],float);u=np.array([ux,uy],float);v=np.array([vx,vy],float);a=c-u*r;b=c+v*r
        if math.dist(p,a)>1e-3:o.append(line(p,a))
        else:o.append(line(p,a+1e-4*u))
        o.append([a,a+u*r*k,b-v*r*k,b]);p=b
    return [(o,True)]
def gear(x,y,R,r,n):
    pts=[]
    for i in range(int(n)):
        a=2*math.pi*i/n-math.pi/2;t=math.pi/n;pts+=[(a-t*.46,R),(a+t*.46,R),(a+t*.86,r),(a+t*1.14,r)]
    Q=[np.array([x+q*math.cos(a),y+q*math.sin(a)]) for a,q in pts];return [(soften([line(Q[i],Q[(i+1)%len(Q)]) for i in range(len(Q))],True,.9),True)]
class Part:pass
def tf(sub,mx,my,cx=12,cy=12):
    f=lambda p:np.array([2*cx-p[0] if mx else p[0],2*cy-p[1] if my else p[1]]);return [([[f(p) for p in c] for c in s],z) for s,z in sub]
GRID={24:(1,0),20:(1.2,0),16:(1.5,.75)} # where the middle of a line stands: a 1.75 line is 1.17, 1.46 or 1.75 px wide
def fit(V,u=1,ph=0):
    """moves the straight edges V (coordinates on the 24 grid) onto whole units, where a 1.75 line covers two pixels evenly at 24 px, without closing a gap"""
    V=sorted({round(v,3) for v in V})
    if len(V)<1:return V,V
    sy=all(any(abs(24-v-u)<.02 for u in V) for v in V);A=[v for v in V if v<12.01] if sy else V
    best={None:(0,[])}
    for i,v in enumerate(A):
        nb={}
        t=(v-ph)/u
        for c in ({v} if sy and abs(v-12)<.02 else {math.floor(t)*u+ph,math.ceil(t)*u+ph,v}):
            if abs(c-v)>.501*u:continue
            cost=(.75 if abs((c-ph)/u-round((c-ph)/u))>1e-6 else abs(c-v)/u+(.02 if (c>v)==(v<12) else 0))
            if sy and v<11.99 and i==len(A)-1 and 24-2*v<4 and c>v+.06:continue
            for q,(k,L) in best.items():
                if q is not None:
                    og=v-A[i-1]
                    if c-q<(og-.12 if og<4.2 else og-1):continue
                if c not in nb or nb[c][0]>k+cost:nb[c]=(k+cost,L+[c])
        best=nb
        if not best:return V,V
    N=min(best.values(),key=lambda z:z[0])[1]
    if sy:M={v:n for v,n in zip(A,N)};N=[M[v] if v in M else 24-M[min(A,key=lambda u:abs(24-v-u))] for v in V]
    return V,[float(n) for n in N]
def snap(d,px=24):
    X=[];Y=[]
    for x in d.split(';'):
        m=re.match(r'([1-4])([fksoFqzabhe]*)(?:r([\d.]+))? ?(.*)$',x);g=m[4]
        if 's' in m[2]:continue
        if g[0]=='@':
            if g[1]=='r':v=[float(z) for z in g[3:].split()];X+=[v[0],v[0]+v[2]];Y+=[v[1],v[1]+v[3]]
            continue
        for seg,c in parse(g):
            for q in seg:
                if not straight(q):continue
                (x0,y0),(x1,y1)=q[0],q[3]
                if abs(x0-x1)<.02 and abs(y0-y1)>=2.4:X.append(float(x0))
                if abs(y0-y1)<.02 and abs(x0-x1)>=2.4:Y.append(float(y0))
    f=[]
    for V in(X,Y):
        a,b=fit(V,*GRID[px]);f.append((lambda t,a=a,b=b:float(np.interp(t,a,b)+(min(0,t-a[0])+max(0,t-a[-1])))) if a else float)
    return f
def warp(seg,wx,wy):
    f=lambda p:np.array([wx(p[0]),wy(p[1])]);o=[]
    for c in seg:
        if straight(c):o.append(line(f(c[0]),f(c[3])));continue
        a,b=f(c[0]),f(c[3]);o.append([a,c[1]+(a-c[0]),c[2]+(b-c[3]),b]) # the ends move, the curve keeps its pull
    return o
def wshape(k,v,wx,wy):
    if k=='r':x,y,w,h=v[:4];return [wx(x),wy(y),wx(x+w)-wx(x),wy(y+h)-wy(y),*v[4:]]
    return [wx(v[0]),wy(v[1]),*v[2:]] if len(v)>1 else v
PART=re.compile(r'([1-4])([fksoFqzabhe]*)(?:r([\d.]+))? ?(.*)$')
def fnum(v):return ('%.4f'%v).rstrip('0').rstrip('.') or '0'
def frame(d,s,dx,dy):
    """the optical frame of a symbol: its centre lines grow about the middle of the box and move, the stroke keeps its width"""
    X=lambda v:12+(v-12)*s+dx;Y=lambda v:12+(v-12)*s+dy;o=[]
    for x in d.split(';'):
        m=PART.match(x);g=m[4];h='%s%s%s '%(m[1],m[2],'r'+fnum(float(m[3])*s) if m[3] else '')
        if g[0]=='@':
            k=g[1]
            if k=='L':t=g[2:].split();v=[float(z) for z in t[1:]];o.append(h+'@L %s %s %s %s %s'%(t[0],fnum(v[0]*s),fnum(X(v[1])),fnum(Y(v[2])),fnum(v[3] if len(v)>3 else 1)));continue
            v=[float(z) for z in g[3:].split()]
            if k=='r':v=[X(v[0]),Y(v[1]),v[2]*s,v[3]*s,v[4]*s]
            elif k=='g':v=[X(v[0]),Y(v[1]),v[2]*s,v[3]*s,v[4]]
            else:v=[X(v[0]),Y(v[1]),v[2]*(1 if k=='d' else s)] # a dot keeps its size
            o.append(h+f'@{k} '+' '.join(map(fnum,v)));continue
        p=''
        for seg,cl in parse(g):
            p+='M'+fnum(X(seg[0][0][0]))+' '+fnum(Y(seg[0][0][1]))
            for i,c in enumerate(seg):
                if cl and i==len(seg)-1 and straight(c):continue
                p+=('L'+fnum(X(c[3][0]))+' '+fnum(Y(c[3][1]))) if straight(c) else 'C'+' '.join(fnum(f(v)) for q in c[1:] for f,v in((X,q[0]),(Y,q[1])))
            if cl:p+='z'
        o.append(h+p)
    return ';'.join(o)
def lines(f):
    for l in open(f'{H}/drawings/{f}.txt',encoding='utf-8'):
        l=l.rstrip('\n')
        if l.strip() and l[0]!='#':yield l
BOLD=550 # from this weight on, a symbol that has a bold drawing uses it
def load(px=24):
    """name -> its drawing for a size in pixels: the parts, and the parts of its bold drawing when it has one"""
    S={};SM=dict(l.split('|') for l in lines('small')) if px==16 else {} # a symbol too fine for 16 px has a simpler drawing there
    for l in lines('symbols'):
        n,d=l.split('|');assert n not in S,n;S[n]=dict(name=n,src=SM.get(n,d))
    assert not set(SM)-set(S),set(SM)-set(S)
    GB=dict(l.split('|') for l in lines('bold'));CA={l.split()[0]:[float(v) for v in l.split()[1:]] for l in lines('frame')}
    assert not set(GB)-set(S),set(GB)-set(S)
    assert not set(CA)-set(S),set(CA)-set(S)
    def build(n,d,px):
        ps=[]
        if n in CA:d=frame(d,*CA[n])
        wx,wy=snap(d,px)
        for x in d.split(';'):
            m=PART.match(x);assert m,(n,x);p=Part();p.layer=int(m[1]);fl=m[2];p.f='f' in fl;p.k='k' in fl;p.s='s' in fl;p.o='o' in fl;p.F='F' in fl;p.b='b' in fl;p.h='h' in fl;p.e='e' in fl;p.ends=(not('q' in fl or 'a' in fl),not('q' in fl or 'z' in fl));p.at=None;p.kind='path';g=m[4]
            if g[0]=='@' and g[1]=='L':
                t=g[2:].split();v=[float(z) for z in t[1:]]+[1.]*(5-len(t));p.kind='L';p.s=True;p.v=(t[0],v[0],wx(v[1]),v[2],v[3])
                p.sub=[]
                for c in letter(*p.v,1.75):
                    q=[];cur=c[0][1]
                    for op in c[1:]:
                        if math.dist(cur,op[-1])>1e-4:q.append(line(cur,op[1]) if op[0]=='L' else [cur,*op[1:]])
                        cur=op[-1]
                    if math.dist(cur,c[0][1])>1e-4:q.append(line(cur,c[0][1]))
                    p.sub.append((q,True))
            elif g[0]=='@':
                v=wshape(g[1],[float(z) for z in g[3:].split()] if len(g)>2 else [],wx,wy);p.kind=g[1];p.at=(*v[:2],v[2]) if len(v)>2 else None
                p.sub={'c':circle,'d':diamond,'D':diamond,'r':rrect,'g':gear}[g[1]](*v) if g[1] in 'cdDrg' else [([line((v[0]-v[2],v[1]),(v[0]+v[2],v[1]))],False)]
                if g[1]=='D':p.sub=[(soften_d(v),True)]
                if g[1] in '+x':p.v=v
                if g[1]=='d':p.s=True
            else:p.sub=[(soften(a,c,float(m[3] or 0)) if m[3] else a,c) for a,c in ((warp(a,wx,wy),c) for a,c in parse(g))]
            ps.append(p)
        return ps
    def res(n,key='parts'):
        """key: parts = the drawing, gp = the bold drawing, or None"""
        s=S[n]
        if key in s:return s[key]
        d=s['src'];s.setdefault('mod',None);r=None;own=GB.get(n)
        if d[0]=='=':
            t=d[1:].split();mx='mx' in t;my='my' in t
            for m in t[1:]:
                if m in('slash','badge+','badge!'):s['mod']=m
            b=None if key=='gp' and own else res(t[0],key)
            if S[t[0]].get('mod'):s['mod']=S[t[0]]['mod']
            if b is not None:
                r=[]
                for q in b:
                    assert q.kind!='L' or not(mx or my),n
                    p=Part();p.__dict__.update(q.__dict__);p.sub=tf(q.sub,mx,my);p.at=(24-q.at[0] if mx else q.at[0],24-q.at[1] if my else q.at[1],q.at[2]) if q.at else None
                    if q.kind in '+x':p.v=[24-q.v[0] if mx else q.v[0],24-q.v[1] if my else q.v[1],q.v[2]]
                    r.append(p)
        elif key=='parts':r=build(n,d,px)
        if key=='gp' and own:r=build(n,own,px)
        s[key]=r;return r
    for n in S:res(n)
    for n in S:
        g=res(n,'gp');S[n]['g']=dict(name=n,parts=g,mod=S[n]['mod']) if g else None
    return S
def soften_d(v):
    x,y,r=v;P=[(x+r,y),(x,y+r),(x-r,y),(x,y-r)];return soften([line(P[i],P[(i+1)%4]) for i in range(4)],True,r*.30)
def plus(x,y,r,w,fl,rot):
    """one contour: a cross with opened ends"""
    h=w/2;e=h*(1+fl);L=min(FLEN,r*.8);o=[];q=[]
    for i in range(4):
        a=math.pi/2*i+(math.pi/4 if rot else 0);u=np.array([math.cos(a),math.sin(a)]);v=np.array([-u[1],u[0]]);c=np.array([x,y],float)
        q.append((c+u*h-v*h,c+u*(r-L)-v*h,c+u*r-v*e,c+u*r+v*e,c+u*(r-L)+v*h,c+u*h+v*h,u))
    o=[('M',q[0][0])]
    for i,(a,b,c1,c2,d,e2,u) in enumerate(q):
        if i:o.append(('L',a))
        o+=[('L',b),('C',b+u*L*.55,c1-(c1-b)*.12,c1),('L',c2),('C',c2-(c2-d)*.12,d+u*L*.55,d),('L',e2)]
    return [o]
def contours(p,w,fl):
    """the ink of one part as a stroke (or a solid), + = ink, - = hole"""
    if p.kind=='L':return letter(*p.v,w)
    if p.kind=='c':
        x,y,r=p.at
        if p.s:r=max(.5,r+w/2-.875);return [oval(x,y,r,r)]
        return list(oring(x,y,r,w))
    if p.kind in '+x' and p.kind!='path':return [orient(c,1) for c in plus(*p.v,w,fl,p.kind=='x')]
    out=[]
    if p.kind in('d','D') and p.s and p.kind!='path':
        x,y,r=p.at;r=max(.5,r+(w/2-.875)*(.8 if p.kind=='d' else 1.1));c=[];q=(diamond(x,y,r)[0][0] if p.kind=='d' else soften_d((x,y,r)));k=[('M',q[0][0])]+[('C',z[1],z[2],z[3]) for z in q];return [orient(k,1)]
    for seg,cl in p.sub:
        if p.s and p.kind in 'dDc' or (p.s and cl):
            g=(w/2-.875)*(.62 if p.kind in('d','path','r') else 1);o,i=ring2(seg,max(1e-3,abs(2*g)));out.append(o if g>0 else rev(i))
        elif cl:out+=list(ring2(seg,w))
        else:out+=[orient(c,1) for c in outline(seg,False,w,fl,*p.ends)]
    return out
