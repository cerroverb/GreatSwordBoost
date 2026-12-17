# Read the game's motion connection tables (which blend follows which animation): python mct.py <beta|retail> <path> <out.json>
import sys,struct,json
from pfbx import jload,al
import pk
JSONS={'beta':'dl/rszbeta_mhwilds.json','retail':'dl/rszw_fixed/rszmhwilds.json'}
STRINGS=('String','Resource','RuntimeType')
class Table:
    def __init__(self,raw,types):
        self.types=types
        magic,resources,userdata,_=struct.unpack('<4s3i',raw[:16]); assert magic==b'USR\0',magic
        self.start=struct.unpack('<3q',raw[16:40])[2]
        R=self.start; m,v,no,ni,nu,_=struct.unpack('<4s5i',raw[R:R+24]); oi,od,ou=struct.unpack('<3q',raw[R+24:R+48]); assert m==b'RSZ\0'
        self.counts=(resources,userdata,nu)
        self.objects=struct.unpack('<%di'%no,raw[R+48:R+48+4*no])
        self.info=[struct.unpack('<2I',raw[R+oi+8*i:R+oi+8*i+8]) for i in range(ni)]
        outside={struct.unpack('<i',raw[R+ou+16*k:R+ou+16*k+4])[0] for k in range(nu)}
        self.items=[None]; p=R+od
        for i,(t,c) in enumerate(self.info[1:],1):
            if i in outside: self.items.append((t,None)); continue
            values={}
            for f in types[t]['fields']: values[f['name']],p=self.read(raw,p,f)
            self.items.append((t,values))
        self.rest=len(raw)-p
    def one(self,raw,p,f):
        # alignment in these files counts from the start of the RSZ block
        p=self.start+al(p-self.start,f['align'])
        if f['type'] in STRINGS:
            n=struct.unpack('<i',raw[p:p+4])[0]; return raw[p+4:p+4+2*n].decode('utf-16le').strip('\0'),p+4+2*n
        b=raw[p:p+f['size']]; p+=f['size']
        if f['type'] in ('Object','UserData'): return ('ref',struct.unpack('<i',b)[0]),p
        if f['type']=='F32': return struct.unpack('<f',b)[0],p
        if f['size']<=8: return int.from_bytes(b,'little',signed=f['type'].startswith('S')),p
        return b.hex(),p
    def read(self,raw,p,f):
        if not f['array']: return self.one(raw,p,f)
        p=self.start+al(p-self.start,4); n=struct.unpack('<i',raw[p:p+4])[0]; p+=4; assert 0<=n<100000,(f['name'],n); out=[]
        for _ in range(n): v,p=self.one(raw,p,f); out.append(v)
        return out,p
    def tree(self,i):
        t,values=self.items[i]
        if values is None: return {'userdata':self.types[t]['name']}
        go=lambda v:(self.tree(v[1]) if v[1] else None) if isinstance(v,tuple) else [go(x) for x in v] if isinstance(v,list) else v
        return {k:go(v) for k,v in values.items()}
def types_of(which):
    types=jload(JSONS[which])
    if which=='beta':        # the beta's link entries hold two more numbers than the type dump knows, the values seen are -1 and 2
        link=next(t for t in types.values() if t['name'].endswith('cLinkMotionElement.cLinkMotion'))
        number=next(f for f in link['fields'] if f['name']=='_StartFrame')
        link['fields']+=[dict(number,name='_BetaExtra1'),dict(number,name='_BetaExtra2')]
    return types
def load(which,path): return Table(pk.get(which,path),types_of(which))
if __name__=='__main__':
    t=load(sys.argv[1],sys.argv[2]); print('objects',len(t.objects),'instances',len(t.info),'counts',t.counts,'unread bytes',t.rest)
    json.dump(t.tree(t.objects[0]),open(sys.argv[3],'w',encoding='utf8'),indent=1)
