# Read and write .pfb.18 effect-provider prefabs. convert(): the beta's great sword effect list in this game's format.
import struct,json,copy
def jload(p): return {int(k,16):v for k,v in json.load(open(p,encoding='utf8')).items() if isinstance(v,dict) and 'fields' in v and k!='metadata'}
def al(p,a): return (p+a-1)//a*a
class Pfb:
    def __init__(s,b,J):
        s.J=J; (m,ng,nr,nref,nud,_)=struct.unpack('<4s5i',b[:24]); oref,ores,oud,od=struct.unpack('<4q',b[24:56]); assert m==b'PFB\0' and nref==0 and nud==0
        s.go=[list(struct.unpack('<3i',b[56+12*i:68+12*i])) for i in range(ng)]; s.res=[]
        for i in range(nr):
            o=struct.unpack('<q',b[ores+8*i:ores+8*i+8])[0]; e=o
            while b[e:e+2]!=b'\0\0': e+=2
            s.res.append(b[o:e].decode('utf-16le'))
        R=od; (m,v,no,ni,nu,_)=struct.unpack('<4s5i',b[R:R+24]); oi,odat,ou=struct.unpack('<3q',b[R+24:R+48]); assert m==b'RSZ\0' and nu==0; s.ver=v
        s.obj=list(struct.unpack('<%di'%no,b[R+48:R+48+4*no])); s.inst=[None]; p=R+odat
        s.info=[struct.unpack('<2I',b[R+oi+8*i:R+oi+8*i+8]) for i in range(ni)]
        for t,c in s.info[1:]:
            vals=[]
            for f in J[t]['fields']: v,p=s.rd(b,p,f); vals.append(v)
            s.inst.append([t,c,vals])
        s.tail=b[p:]
    def rd1(s,b,p,f):
        p=al(p,f['align'])
        if f['type'] in('String','Resource','RuntimeType'):
            n=struct.unpack('<i',b[p:p+4])[0]; return b[p+4:p+4+2*n],p+4+2*n
        return b[p:p+f['size']],p+f['size']
    def rd(s,b,p,f):
        if not f['array']: return s.rd1(b,p,f)
        p=al(p,4); n=struct.unpack('<i',b[p:p+4])[0]; p+=4; o=[]; assert 0<=n<5000,(f['name'],n)
        for _ in range(n): v,p=s.rd1(b,p,f); o.append(v)
        return o,p
    def write(s):
        o=bytearray(56)
        for g in s.go: o+=struct.pack('<3i',*g)
        oref=len(o); o+=b'\0'*(al(len(o),16)-len(o)); ores=len(o); o+=b'\0'*(8*len(s.res)); o+=b'\0'*(al(len(o),16)-len(o)); oud=len(o)
        for i,r in enumerate(s.res): struct.pack_into('<q',o,ores+8*i,len(o)); o+=r.encode('utf-16le')+b'\0\0'
        R=len(o); struct.pack_into('<4s5i4q',o,0,b'PFB\0',len(s.go),len(s.res),0,0,0,oref,ores,oud,R)
        o+=b'\0'*48
        for x in s.obj: o+=struct.pack('<i',x)
        oi=len(o)-R; o+=struct.pack('<2I',*s.info[0])
        for t,c,_ in s.inst[1:]: o+=struct.pack('<2I',t,c)
        o+=b'\0'*(al(len(o),16)-len(o)); odat=len(o)-R
        struct.pack_into('<4s5i3q',o,R,b'RSZ\0',s.ver,len(s.obj),len(s.inst),0,0,oi,odat,odat)
        def w1(v,f):
            o.extend(b'\0'*(al(len(o),f['align'])-len(o)))
            if f['type'] in('String','Resource','RuntimeType'): o.extend(struct.pack('<i',len(v)//2))
            o.extend(v)
        for t,c,vals in s.inst[1:]:
            for f,v in zip(s.J[t]['fields'],vals):
                if f['array']:
                    o.extend(b'\0'*(al(len(o),4)-len(o))); o.extend(struct.pack('<i',len(v)))
                    for x in v: w1(x,f)
                else: w1(v,f)
        return bytes(o)+s.tail
    def name(s,i): return s.J[s.inst[i][0]]['name']
    def get(s,i,f):
        F=s.J[s.inst[i][0]]['fields']; k=[x['name'] for x in F].index(f); return s.inst[i][2][k]
    def set(s,i,f,v):
        F=s.J[s.inst[i][0]]['fields']; k=[x['name'] for x in F].index(f); s.inst[i][2][k]=v
if __name__=='__main__':
    JB,JR=jload('dl/rszbeta_mhwilds.json'),jload('dl/rszw_fixed/rszmhwilds.json')
    for n,J in(('retail',JR),('beta',JB)):
        for f in('epvr_it00','epvr_it00_wep'):
            b=open('out/vfx/%s/%s.pfb.18'%(n,f),'rb').read()
            try: P=Pfb(b,J); w=P.write(); print(n,f,len(P.go),len(P.res),len(P.inst),'tail',len(P.tail),'round trip identical',w==b,len(w),len(b))
            except Exception as e: print(n,f,'FAIL',repr(e)[:200])
    B=Pfb(open('out/vfx/beta/epvr_it00.pfb.18','rb').read(),JB); R=Pfb(open('out/vfx/retail/epvr_it00.pfb.18','rb').read(),JR)
    cb={t:c for t,c in B.info[1:]}; cr={t:c for t,c in R.info[1:]}
    for t in sorted(set(cb)|set(cr)): print('%08x %-60s beta %s retail %s'%(t,JR[t]['name'],cb.get(t) and hex(cb[t]),cr.get(t) and hex(cr[t])))
    print(B.info[0],R.info[0],B.go,R.go)
