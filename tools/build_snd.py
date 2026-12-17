# The beta's two sound banks (great sword boost effects; bracer) under our own names, ready for the dynamic bank load.
import struct,os
from gbank import load
from pk import get
def fnv(s):
    h=2166136261
    for c in s.lower().encode(): h=(h*16777619)&0xffffffff; h^=c
    return h
N='out/pkg/natives/STM/'
def reid(b,old,new,n):
    o=struct.pack('<I',old); assert b.count(o)==n,(b.count(o),n); return b.replace(o,struct.pack('<I',new))
def chunks(d):
    x=0;o=[]
    while x+8<=len(d): t,l=d[x:x+4],struct.unpack('<I',d[x+4:x+8])[0]; o.append((t,d[x:x+8+l])); x+=8+l
    assert x==len(d); return o
def plays(O): return sum(1 for t,b in O.values() if t==3 and b[1]==4)
GAME_LIST='out/snd/retail/wp00_m_banklistdata.user.3'
def user(name):
    """A soundlib.SoundBankListData with one bank. Layout and class numbers are those of the game's own list for the great sword."""
    game=open(GAME_LIST,'rb').read(); rsz=game.index(b'RSZ\0'); instances=struct.unpack_from('<Q',game,rsz+24)[0]
    bank='@Sound/Wwise/%s.sbnk'%name; text=(bank+'\0').encode('utf-16le')
    table=0x30; strings=table+8; start=strings+len(text)
    head=b'USR\0'+struct.pack('<3I4Q',1,0,0,table,strings,start,0)+struct.pack('<Q',strings)+text
    info=game[rsz+48:rsz+instances+16]                       # the object table, the empty first instance and the list's class
    data=-(-(start+48+len(info))//16)*16-start               # the values begin at a multiple of 16 in the file
    body=game[rsz:rsz+24]+struct.pack('<3Q',instances,data,data)+info
    return head+body.ljust(data,b'\0')+struct.pack('<2I',1,len(bank)+1)+text
def put(p,b): os.makedirs(os.path.dirname(N+p),exist_ok=True); open(N+p,'wb').write(b); print(p,len(b))
r=get('retail','natives/stm/sound/wwise/wp00_cmn_effect.sbnk.1.x64'); print('retail header',r[8:8+40].hex(' ',4))
# 1: great sword boost sounds: media bank + event bank in one file
ev,_,_,O=load('out/snd/beta/wp00_cmn_effect_2_00_00.sbnk.1.x64'); md=open('out/snd/beta/boost_media.sbnk','rb').read()
n1='gs_bracr_wp_v1'; n2='gs_bracr_br_v1'
h=[c for t,c in chunks(ev) if t==b'HIRC'][0]; h=reid(h,0xc611dc1c,fnv(n1),plays(O)); m=chunks(md); assert [t for t,_ in m]==[b'BKHD',b'DIDX',b'DATA']
mid=struct.unpack('<I',md[12:16])[0]; out=b''.join([reid(m[0][1],mid,fnv(n1),1),m[1][1],m[2][1],h]); put('sound/wwise/%s.sbnk.1.x64'%n1,out); put('gs_bracr/sound/%s.user.3'%n1,user(n1))
# 2: bracer sounds: one file already
b,_,_,O2=load('out/snd/g/beta_bbdb42171c5f6840.bin'); # the beta's own bracer sub-bus does not exist in this game's init bank: route to its parent bus
put('sound/wwise/%s.sbnk.1.x64'%n2,reid(reid(b,0xe63ea841,fnv(n2),1+plays(O2)),0x4e73af4f,0x7b582a52,1)); put('gs_bracr/sound/%s.user.3'%n2,user(n2))
print(n1,hex(fnv(n1)),n2,hex(fnv(n2)))
# every bus, attenuation and parent named in the banks must exist here or in the retail init bank
init=get('retail','natives/stm/sound/wwise/init.sbnk.1.x64')
for nm,o in((n1,O),(n2,load(N+'sound/wwise/%s.sbnk.1.x64'%n2)[3])):
    miss=set()
    for i,(t,x) in o.items():
        if t in(5,6,7): bus,par=struct.unpack("<II",x[5:13]); miss|={hex(v) for v in(bus,par) if v and v not in o and struct.pack('<I',v) not in init}
    print(nm,'missing buses/parents',miss)
# The trigger lists that belong to the banks: the beta's own records. Fields the beta no longer has get the value that this game's great sword list
# (hunterwp00_effect) uses in every record.
from usr import User,beta_layout
from pfbx import jload
JR=jload('dl/rszw_fixed/rszmhwilds.json'); JB=beta_layout(jload('dl/rszbeta_mhwilds.json'))
TRIGGER='soundlib.SoundTriggerInfo'; MISSING=0xffffffff; num=lambda v:struct.unpack('<I',v)[0]
retail=User(get('retail','natives/stm/sound/userdata/11_triggerinfolist/weapon/hunterwp00_effect_triggerinfolistdata.user.3'),JR)
FIELDS=[f['name'] for f in JR[retail.inst[1][0]]['fields']]; used=[i for i in range(1,len(retail.inst)) if retail.name(i)==TRIGGER and num(retail.get(i,'_EventId'))!=MISSING]
def trigger_list(source,bank,out):
    L=User(open(source,'rb').read(),JB); beta_fields=[f['name'] for f in JB[L.inst[1][0]]['fields']]; L.J=JR
    for x,i in ((x,i) for i,x in enumerate(L.inst) if x and L.name(i)==TRIGGER):
        beta=dict(zip(beta_fields,x[2])); x[1]=retail.inst[used[0]][1]; x[2]=[]
        for n in FIELDS:
            if n not in beta: values={retail.get(k,n) for k in used}; assert len(values)==1,n; beta[n]=values.pop()
            x[2].append(beta[n])
        x[2][FIELDS.index('_StopOnEffectVanished')]=b'\0'        # here animation tracks and the script start these sounds, no effect
    L.res=['@'+bank]; last=len(L.inst)-1; L.inst[last]=[retail.inst[-1][0],retail.inst[-1][1],L.inst[last][2]]; L.set(last,'_Bank',('@'+bank+'\0').encode('utf-16le'))
    L.ver=retail.ver; b=L.write(); assert User(b,JR).write()==b; put(out,b)
    return {num(L.get(i,'_TriggerId')):num(L.get(i,'_EventId')) for i in range(1,last)}
t1=trigger_list('out/snd/beta/boost_triggerlist.bin','Sound/Wwise/%s.sbnk'%n1,'gs_bracr/sound/gs_bracr_wp_triggers.user.3')
t2=trigger_list('out/snd/g/beta_2e266cf9270a0c3b.bin','Sound/Wwise/%s.sbnk'%n2,'gs_bracr/sound/gs_bracr_br_triggers.user.3')
for t,events in((t1,O),(t2,O2)): print('events missing in the bank',[hex(e) for e in t.values() if e!=MISSING and e not in events])
