# every record of this game's effect list must still be in the merged one, unchanged
import struct
from pfbx import *
JR=jload('dl/rszw_fixed/rszmhwilds.json')
A=Pfb(open('out/vfx/retail/epvr_it00.pfb.18','rb').read(),JR); B=Pfb(open('out/vfx/epvr_it00_new.pfb.18','rb').read(),JR)
def deep(P,i):
    t,c,v=P.inst[i]; o=[t,c]
    for f,x in zip(JR[t]['fields'],v):
        if f['type'] in('Object','UserData'):
            g=lambda y: deep(P,struct.unpack('<i',y)[0]) if struct.unpack('<i',y)[0] else None
            o.append([g(y) for y in x] if isinstance(x,list) else g(x))
        else: o.append(x)
    return o
nm=lambda P,g:P.get(P.obj[g[0]],'Name').decode('utf-16le').strip('\0')
def el(P,g):
    i=P.obj[g[0]+g[2]]
    return [struct.unpack("<i",x)[0] for x in P.get(i,"Elements")] if "Elements" in [f["name"] for f in JR[P.inst[i][0]]["fields"]] else []
ga={nm(A,g):g for g in A.go}; gb={nm(B,g):g for g in B.go}
for n,g in ga.items():
    h=gb[n]; ok=g[1:]==h[1:]
    for k in range(g[2]+1):
        x,y=deep(A,A.obj[g[0]+k]),deep(B,B.obj[h[0]+k])
        if x!=y:
            ea=[deep(A,i) for i in el(A,g)]; eb=[deep(B,i) for i in el(B,h)]
            print('  ',n,'part',k,'differs; old elements all kept in order:',[e for e in eb if e in ea]==ea,'added',len(eb)-len(ea))
    print(n,'same tree',ok,'elements',len(el(A,g)),'->',len(el(B,h)))
print('new sections',[n for n in gb if n not in ga],'resources kept',B.res[:len(A.res)]==A.res,'parents',[g for g in B.go])
