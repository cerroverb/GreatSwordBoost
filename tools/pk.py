import sys,paths; sys.path.insert(0,paths.REPO+'tools')
import pak
_c={}
ROOT={'beta':paths.BETA.rstrip('/'),'retail':paths.GAME.rstrip('/')}
def paks(w):
    if w not in _c: _c[w]=pak.open_paks(ROOT[w])
    return _c[w]
def get(w,p):
    k,hh=pak.find(paks(w),p); return k.read(hh) if k else None
