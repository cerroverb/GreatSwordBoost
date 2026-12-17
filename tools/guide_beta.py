# the beta's action guide table for the great sword (its rows have four more numbers than this game's)
import struct,json,sys,uuid,os,paths; sys.path.insert(0,paths.REPO+'action-guide')
from rszrw import Rsz,u
from msgrw import Msg
F={'t':'common/player/actionguide/actionguidedata_wp00.user.3','n':'common/player/actionguide/actionguidedata_wp00name.user.3','m':'text/excel_action/actionguidedatanametext_wp00.msg.23'}
for g in('beta','retail'):
    for k,p in F.items():
        o='out/aguide/%s/%s.bin'%(g,k)
        if not os.path.exists(o): from pk import get; open(o,'wb').write(get(g,'natives/stm/gamedesign/'+p))
JB=json.load(open('dl/rszbeta_mhwilds.json',encoding='utf-8')); JR=json.load(open('dl/rszw_fixed/rszmhwilds.json',encoding='utf-8'))
def names(g):
    n=Rsz('out/aguide/%s/n.bin'%g,JR); m=Msg('out/aguide/%s/m.bin'%g); e=m.langs.index(1); mg={str(x['guid']):x['text'][e] for x in m.entries}
    return {u(n.get(i,'_Action')):mg.get(str(uuid.UUID(bytes_le=n.get(i,'_ActionName')))) for i in range(1,len(n.inst)) if n.cls(i)['name'].endswith('cData')},mg,n
BOOSTED='out/aguide/beta/boosted.bin'
if not os.path.exists(BOOSTED): from pk import get; open(BOOSTED,'wb').write(get('beta','natives/stm/gamedesign/common/player/actionguide/actionguidedata_wp00_mr.user.3'))
def boosted_swaps():
    """{(state, move)} of the normal rows that a boosted row with the same place in the list replaces."""
    normal={r['x'][2]:r for r in beta_rows()}; SHOWN_WHILE_BOOSTED=1
    return {(r['action'],normal[r['x'][2]]['to']) for r in beta_rows(BOOSTED) if r['x'][3]==SHOWN_WHILE_BOOSTED and r['x'][2] in normal}
def beta_rows(path='out/aguide/beta/t.bin'):
    d=open(path,'rb').read(); b=d.find(b'RSZ\0'); io,do,uo=struct.unpack_from('<3q',d,b+24); ni=struct.unpack_from('<i',d,b+12+0)[0]
    ni=struct.unpack_from('<4s5i',d,b)[3]; inf=[struct.unpack_from('<II',d,b+io+8*i) for i in range(ni)]; p=b+do; R=[]; keys={}
    I=lambda:0
    for i in range(1,ni):
        n=JB['%x'%inf[i][0]]['name']
        def w():
            nonlocal p; v=struct.unpack_from('<i',d,p)[0]; p+=4; return v
        def arr(): return [w() for _ in range(w())]
        if n.endswith('_Serializable'): keys[i]=w()
        elif n.endswith('cData'):
            r=dict(index=w(),unique=w(),action=w(),to=w(),x=[w(),w(),w(),w()],flags=w(),before=w(),view=w()); r['in']=[keys[k] for k in arr()]; r['type']=arr(); r['ls'],r['rs']=w(),w(); r['mkb']=[keys[k] for k in arr()]; r['mtype']=arr(); r['ui']=arr(); r['uim']=arr(); r['multi']=w(); R.append(r)
    return R
if __name__=='__main__':
    nb,mb,_=names('beta'); nr,mr,_=names('retail'); R=beta_rows(); print(len(R),'rows; names',len(nb),len(nr))
    print('only beta',{k:v for k,v in nb.items() if k not in nr}); print('only retail',{k:v for k,v in nr.items() if k not in nb}); print('renamed',[(nr[k],nb[k]) for k in nb if k in nr and nb[k]!=nr[k]])
    last=None
    for r in R:
        if r['action']!=last: print('==',r['action'],nb.get(r['action'])); last=r['action']
        print('   ',r['x'],r['flags'],'->',nb.get(r['to'],r['to']),r['in'],r['type'],'view',r['view'],'multi',r['multi'],'ls',r['ls'],'before',r['before'] if r['before']!=-421454208 else '')
