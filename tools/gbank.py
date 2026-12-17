import struct,sys,glob
def load(p):
    d=open(p,'rb').read(); x=0; C={}
    while x+8<=len(d): t,l=d[x:x+4],struct.unpack('<I',d[x+4:x+8])[0]; C[t]=(x+8,l); x+=8+l
    med={}
    if b'DIDX' in C:
        o,l=C[b'DIDX']
        for k in range(o,o+l,12):
            i,a,s=struct.unpack('<3I',d[k:k+12]); med[i]=d[C[b'DATA'][0]+a:C[b'DATA'][0]+a+s]
    O={}
    if b'HIRC' in C:
        q=C[b'HIRC'][0]; n=struct.unpack('<I',d[q:q+4])[0]; x=q+4
        for _ in range(n): ty,ln,i=d[x],*struct.unpack('<II',d[x+1:x+9]); O[i]=(ty,d[x+9:x+5+ln]); x+=5+ln
    return d,C,med,O
def kids(O,i):
    # last field of containers: count + child ids; take every id of the object body that names another object whose body names i as parent
    b=O[i][1]; r=[]
    for k in range(len(b)-3):
        v=struct.unpack('<I',b[k:k+4])[0]
        if v in O and v!=i and O[v][0] in(2,5,6,7,9) and (O[v][1][22:26] if O[v][0]==2 else O[v][1][9:13])==struct.pack('<I',i): 
            if v not in r: r.append(v)
    return r
def wem(b):
    # riff: duration from fmt + fact-like data
    if b[:4]!=b'RIFF': return '?'
    x=12; sr=ch=av=None; ds=0; loop=b'smpl' in b[:400]
    while x+8<=len(b):
        t,l=b[x:x+4],struct.unpack('<I',b[x+4:x+8])[0]
        if t==b'fmt ': ch,sr,av=struct.unpack('<HII',b[x+10:x+20]); smp=struct.unpack('<I',b[x+8+24:x+8+28])[0] if l>=28 else 0
        if t==b'data': ds=l
        x+=8+l+(l&1)
    return '%.2fs%s'%(smp/sr if smp and smp/sr<100 else ds/av,' loop' if loop else '')
def tree(O,med,i,dep=0):
    t,b=O[i]
    if t==2:
        s=struct.unpack('<I',b[5:9])[0]; return '%d:%s'%(s,wem(med[s]) if s in med else 'not here')
    return {5:'rand',6:'switch',7:'mix',9:'blend'}.get(t,str(t))+'['+', '.join(tree(O,med,k,dep+1) for k in kids(O,i))+']'
def show(p,names={}):
    d,C,med,O=load(p); print('==',p.split('/')[-1],'media',len(med),'objects',len(O))
    for i,(t,b) in O.items():
        if t!=4: continue
        a=[]
        for j in range(b[0]):
            v=struct.unpack('<I',b[1+4*j:5+4*j])[0]; ab=O[v][1]; tg=struct.unpack('<I',ab[2:6])[0]
            dl=''; a.append({4:'play',1:'stop',2:'pause'}.get(ab[1],hex(ab[1]))+' '+(tree(O,med,tg) if tg in O and ab[1]==4 else hex(tg))+(' props '+ab[6:].hex() if ab[1]==4 and len(ab)>18 else ''))
        print(hex(i),names.get(i,''),a)
if __name__=='__main__':
    for p in sys.argv[1:]: show(p)
