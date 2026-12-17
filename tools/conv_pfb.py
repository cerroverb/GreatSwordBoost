# this game's epvr_it00 + the beta's additions (section 13, element 300 of sections 0 and 2). Nothing that exists is changed.
import struct,copy,os
from pfbx import *
JB,JR=jload('dl/rszbeta_mhwilds.json'),jload('dl/rszw_fixed/rszmhwilds.json')
b=open('out/vfx/beta/epvr_it00.pfb.18','rb').read()
for n,J,f in(('beta',JB,'epvr_it00'),('retail',JR,'epvr_it00_wep'),('beta',JB,'epvr_it00_wep')):
    x=open('out/vfx/%s/%s.pfb.18'%(n,f),'rb').read(); y=Pfb(x,J).write(); d=[i for i in range(len(x)) if x[i]!=y[i]]; print(n,f,'differing bytes',len(d),[(hex(i),x[i],y[i]) for i in d[:6]])
B=Pfb(b,JB); R=Pfb(open('out/vfx/retail/epvr_it00.pfb.18','rb').read(),JR)
CR={t:c for t,c in R.info[1:]}
ref=lambda v:struct.unpack('<i',v)[0]
EL=next(t for t in CR if JR[t]['name']=='via.effect.script.EPVStandardData.Element')
def conv(i):                         # one beta instance as this game's
    t,c,v=B.inst[i]; FB={f['name']:x for f,x in zip(JB[t]['fields'],v)}
    return [t,CR[t],[copy.deepcopy(FB[f['name']]) for f in JR[t]['fields']]]
def objfields(J,t): return [k for k,f in enumerate(J[t]['fields']) if f['type'] in('Object','UserData')]
def deps(i):                         # instance i of the beta with everything it refers to, children first
    o=[]
    def go(i):
        t,_,v=B.inst[i]
        for k in objfields(JB,t):
            if JB[t]['fields'][k]['name']=='_betaExtra': assert v[k] in([],b'\0\0\0\0'),v[k]; continue
            for x in (v[k] if isinstance(v[k],list) else [v[k]]):
                if ref(x): go(ref(x))
        if i not in o: o.append(i)
    go(i); return o
def remap(ins,m):
    t,c,v=ins
    for k in objfields(JR,t):
        f=lambda x:struct.pack('<i',m[ref(x)]) if ref(x) else x
        v[k]=[f(x) for x in v[k]] if isinstance(v[k],list) else f(v[k])
    return ins
def goname(P,o): return P.get(P.obj[o],'Name').decode('utf-16le').strip('\0')
def insert(at,ids):                  # put beta instances before retail index `at`; returns their new numbers
    n=len(ids); m={i:(i if i<at else i+n) for i in range(len(R.inst))}; m[0]=0
    for x in R.inst[1:]: remap(x,m)
    R.obj=[m[x] for x in R.obj]; mm={b:at+k for k,b in enumerate(ids)}
    new=[remap(conv(i),mm) for i in ids]
    R.inst[at:at]=new; R.info[at:at]=[(x[0],x[1]) for x in new]; return mm
def comp(P,g): return P.obj[P.go[g][0]+P.go[g][2]]
GB={goname(B,g[0]):k for k,g in enumerate(B.go)}; GR={goname(R,g[0]):k for k,g in enumerate(R.go)}
extra=[]
for sec in('00_epvs_hm_land','02_epvs_hm_land'):
    src=[ref(x) for x in B.get(comp(B,GB[sec]),'Elements') if struct.unpack('<i',B.get(ref(x),'ID'))[0]==300]; assert len(src)==1
    order=[struct.unpack('<i',B.get(ref(x),'ID'))[0] for x in B.get(comp(B,GB[sec]),'Elements')]
    at=comp(R,GR[sec]); m=insert(at,deps(src[0])); c=comp(R,GR[sec]); L=R.get(c,'Elements')
    L.insert(order.index(300),struct.pack('<i',m[src[0]])); print(sec,'element 300 at',order.index(300),'of',len(order))
    if sec[:2]=='02':        # 301 = 300 with the Boost Driver's own shape: the beta sets it in the animation (Scale), this game only knows it here
        at=comp(R,GR[sec]); m=insert(at,deps(src[0])); c=comp(R,GR[sec]); L=R.get(c,'Elements'); e=m[src[0]]
        print('scale before',struct.unpack('<%df'%(len(R.get(e,'Scale'))//4),R.get(e,'Scale'))); n=len(R.get(e,'Scale'))//4
        R.set(e,'Scale',struct.pack('<%df'%n,*([0.5,1.2,1.0]+[0]*(n-3)))); R.set(e,'ID',struct.pack('<i',301)); L.insert(order.index(300)+1,struct.pack('<i',e)); extra.append(m)
g=B.go[GB['13_epvs_it00_charge4']]; ids=[]
for o in range(g[0],g[0]+g[2]+1):
    for i in deps(B.obj[o]):
        if i not in ids: ids.append(i)
m=insert(len(R.inst),ids); R.go.append([len(R.obj),g[1],g[2]]); R.obj+=[m[B.obj[o]] for o in range(g[0],g[0]+g[2]+1)]
# section 14: the beta's bracer effects (its list epvr_hm_gauntlet). The beta starts them with a track type this game does not have, and that track
# also sets joint and placement, which this game only knows in the list: one entry per placement, values from the beta's animations.
import hashlib
G=Pfb(open('out/vfx/beta/epvr_hm_gauntlet.pfb.18','rb').read(),JB); EP=next(t for t in JR if JR[t]['name']=='via.effect.script.EffectCustomExternParameter')
def efx(i): return [x.decode('utf-16le').strip('\0') for x in G.get(i,'Resources')][0]
GE={efx(i)[-7:-4]:i for i in range(1,len(G.inst)) if G.name(i)=='app.EPVExpertCommonData.Element'}
vec=lambda v:struct.pack('<4f',*v,0); txt=lambda v:(v+'\0').encode('utf-16le')
def fields(J,t): return [f['name'] for f in J[t]['fields']]
def bracer(src,num,joint,weapon,off=None,rot=None,scale=None,file=None,plain=False):
    i=GE[src]; t,_,v=G.inst[i]; FB=dict(zip(fields(JB,t),v)); ext=[]
    for x in ([] if plain else FB['ExternParameters']):
        et,ec,ev=G.inst[ref(x)]; assert et==EP and fields(JB,et)==fields(JR,et); R.inst.append([et,CR.get(et) or int(JR[et]['crc'],16),copy.deepcopy(ev)]); ext.append(struct.pack('<i',len(R.inst)-1))
    e=[EL,CR[EL],[copy.deepcopy(FB[n]) for n in fields(JR,EL)]]; R.inst.append(e); k=len(R.inst)-1
    for n in('GroupInfoList','GroupNameParameters','LODLevels'): assert R.get(k,n)==[],n
    R.set(k,'ExternParameters',ext); R.set(k,'ID',struct.pack('<i',num)); R.set(k,'JointName',txt(joint)); R.set(k,'ParentDegree',struct.pack('<i',-2 if weapon else 0)); R.set(k,'EffectCache',b'\0')
    R.set(k,'GUID',hashlib.md5(b'gauntlet %d'%num).digest())
    if file: R.set(k,'Resources',[txt('gs_bracr/vfx/%s.efx'%file)])
    if off: R.set(k,'Offset',vec(off))
    if rot: R.set(k,'Rotation',vec(rot))
    if scale: R.set(k,'Scale',vec([scale]*3))
    return k
n0=len(R.inst); src=R.go[-1]
for o in(0,1): x=R.inst[R.obj[src[0]+o]]; R.inst.append(copy.deepcopy(x))
R.set(n0,'Name',txt('14_epvs_gauntlet'))
# the beta ties it to a joint of the bracer model, which lies here as seen from the forearm joint
L=[bracer('001',1,'L_ForearmTwist_HJ_02',False,off=(-.060,.028,-.091),rot=(-2.4,0,-5.8)),
   bracer('000',2,'L_ForearmTwist_HJ_02',False,off=(-.060,.028,-.091),rot=(-2.4,0,-5.8),file='11_pl_gauntlet_000'),
   bracer('002',3,'L_ForearmTwist_HJ_02',False,off=(-.080,.028,-.100),rot=(-2.4,-10.8,-5.8)),
   bracer('000',4,'Spine_2',False,file='11_it00_500',plain=True)]
R.set(L[-1],'ActionOnParentDisappear',struct.pack('<i',2))
for num,kw in((10,{}),(11,dict(off=(-.3,0,-.3),rot=(0,-20,0))),(12,dict(rot=(180,0,0))),(13,dict(off=(-.3,0,-.5),rot=(0,-20,0))),(14,dict(rot=(-30,90,0))),
              (15,dict(rot=(40,0,0),scale=1.1)),(16,dict(rot=(0,-30,0))),(17,dict(rot=(0,-90,0),scale=1.1)),(18,dict(rot=(160,20,0))),
              ): L.append(bracer('010',num,'root',True,**kw))
# started by the script, which names the weapon itself
for num,kw in((19,dict(off=(0,0,-.5),rot=(0,20,0))),(20,dict(rot=(0,-20,0))),(22,{})): L.append(bracer('010',num,'root',False,**kw))
# the blast of a boost pressed while the bracer flashes
L.append(bracer('010',21,'L_ForearmTwist_HJ_02',False,off=(-.026,.077,-.002),rot=(-2.4,-.8,-5.8)))
x=copy.deepcopy(R.inst[R.obj[src[0]+src[2]]]); R.inst.append(x); c=len(R.inst)-1; R.set(c,'Elements',[struct.pack('<i',k) for k in L])
R.go.append([len(R.obj),src[1],2]); R.obj+=[n0,n0+1,c]; R.info+=[(x[0],x[1]) for x in R.inst[len(R.info):]]
print('section 14 entries',len(L),'instances',len(R.inst)-n0)
# this game keeps EffectCache off in this list
for i in m.values():
    if R.inst[i][0]==EL: R.set(i,'EffectCache',b'\0')
# resource table: existing order first, new paths after
paths=[x.decode('utf-16le').strip('\0') for i in range(1,len(R.inst)) if R.inst[i][0]==EL for x in R.get(i,'Resources')]
new=[]
for p in paths:
    q=p.lstrip('@')
    if q not in R.res and p not in R.res and q not in new: new.append(q)
R.res+=new; print('new resources',new)
out=R.write(); open('out/vfx/epvr_it00_new.pfb.18','wb').write(out)
Q=Pfb(out,JR); assert Q.write()==out; print('size',len(out),'objects',len(Q.obj),'instances',len(Q.inst),[goname(Q,g[0]) for g in Q.go])
