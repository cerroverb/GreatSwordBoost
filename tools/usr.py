# Read and write .user.3 files with the record reader of pfbx. Alignment counts from the start of the file.
import struct
from pfbx import Pfb,al
# the beta's sound trigger record has fewer fields than this game's
BETA_TRIGGER=('_PriorityMinDistance','_PriorityDistance','_MaxAttenuation','_StopOnEffectVanished','_TriggerId','_EventId','_OffsetJointHash','_OffsetJointRotation',
    '_OffsetGameObj','_OffsetValue','_OffsetFollow','_StayAlive','_Global','_CullingId1','_CullingId2','_CullingId3','_Priority','_PrioritizeFirst','_Limit',
    '_BookingTime','_FlangingTime','_ReleaseTime','_Mute','_SkipRate','_TriggerRange','_ListenerBitMask')
def beta_layout(J):
    t=next(t for t,v in J.items() if v['name']=='soundlib.SoundTriggerInfo'); v=dict(J[t]); v['fields']=[f for f in v['fields'] if f['name'] in BETA_TRIGGER]
    assert len(v['fields'])==len(BETA_TRIGGER); return {**J,t:v}
class User(Pfb):
    def __init__(s,b,J):
        s.J=J; m,nr,nref,nud=struct.unpack('<4s3i',b[:16]); ores,oud,od=struct.unpack('<3q',b[16:40]); assert m==b'USR\0' and nref==0 and nud==0
        s.res=[]
        for i in range(nr):
            o=struct.unpack('<q',b[ores+8*i:ores+8*i+8])[0]; e=o
            while b[e:e+2]!=b'\0\0': e+=2
            s.res.append(b[o:e].decode('utf-16le'))
        R=od; m,v,no,ni,nu,_=struct.unpack('<4s5i',b[R:R+24]); oi,odat,_=struct.unpack('<3q',b[R+24:R+48]); assert m==b'RSZ\0' and nu==0; s.ver=v
        s.obj=list(struct.unpack('<%di'%no,b[R+48:R+48+4*no])); s.info=[struct.unpack('<2I',b[R+oi+8*i:R+oi+8*i+8]) for i in range(ni)]
        s.inst=[None]; p=R+odat
        for t,c in s.info[1:]:
            vals=[]
            for f in J[t]['fields']: x,p=s.rd(b,p,f); vals.append(x)
            s.inst.append([t,c,vals])
        s.tail=b[p:]
    def write(s):
        o=bytearray(0x30); ores=len(o); o+=b'\0'*(8*len(s.res)); o+=b'\0'*(al(len(o),16)-len(o)); oud=len(o)
        for i,r in enumerate(s.res): struct.pack_into('<q',o,ores+8*i,len(o)); o+=r.encode('utf-16le')+b'\0\0'
        R=len(o); struct.pack_into('<4s3i3q',o,0,b'USR\0',len(s.res),0,0,ores,oud,R); o+=b'\0'*48
        for x in s.obj: o+=struct.pack('<i',x)
        oi=len(o)-R
        for t,c in [s.info[0]]+[(x[0],x[1]) for x in s.inst[1:]]: o+=struct.pack('<2I',t,c)
        o+=b'\0'*(al(len(o),16)-len(o)); odat=len(o)-R; struct.pack_into('<4s5i3q',o,R,b'RSZ\0',s.ver,len(s.obj),len(s.inst),0,0,oi,odat,odat)
        def put(v,f):
            o.extend(b'\0'*(al(len(o),f['align'])-len(o)))
            if f['type'] in('String','Resource','RuntimeType'): o.extend(struct.pack('<i',len(v)//2))
            o.extend(v)
        for t,c,vals in s.inst[1:]:
            for f,v in zip(s.J[t]['fields'],vals):
                if f['array']:
                    o.extend(b'\0'*(al(len(o),4)-len(o))); o.extend(struct.pack('<i',len(v)))
                    for x in v: put(x,f)
                else: put(v,f)
        return bytes(o)+s.tail
