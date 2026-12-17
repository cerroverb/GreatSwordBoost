import struct,pickle,collections,sys
def walk(b):
    H=struct.unpack('<12i',b[:48]); (_,dim,ne,sl,na,nf,nx,ng,gl,nb,nbr,npb)=H; p=48+sl
    strs=p; p+=24*nx+8*nb+2*nbr
    def attrs(p,n):
        o=[]
        for _ in range(n):
            t,s,u=struct.unpack('<iii',b[p:p+12]); 
            if not(0<=t<2000 and 4<=s<400000): raise ValueError('attr %d size %d at %x'%(t,s,p))
            o.append((t,p+12,b[p+12:p+8+s])); p+=8+s
        return o,p
    A=[];E=[]
    for _ in range(na):
        n=struct.unpack('<i',b[p+8:p+12])[0]; a,p=attrs(p+12,n); A.append(a)
    fp0=p
    for _ in range(nf):
        ty=struct.unpack('<I',b[p+12:p+16])[0]
        if ty==196: l=struct.unpack('<i',b[p+20:p+24])[0]; p+=24+2*l; continue
        p+=48
        if ty in(110,144,183,184,202,194,215,217): l=struct.unpack('<i',b[p:p+4])[0]; p+=4+2*l
    for _ in range(ne):
        n=struct.unpack('<i',b[p+12:p+16])[0]; a,p=attrs(p+16,n); E.append(a)
    return H,A,E,p
if __name__=='__main__':
    P=pickle.load(open('efx_pairs.pkl','rb')); bad=collections.Counter(); M=collections.defaultdict(collections.Counter); same=collections.Counter(); tot=collections.Counter(); ex={}
    for l,(b,r) in P.items():
        try: wb=walk(b)
        except Exception as e: bad['beta '+str(e)[:20]]+=1; continue
        try: wr=walk(r)
        except Exception as e: bad['retail '+str(e)[:20]]+=1; continue
        for x,y in zip(wb[1]+wb[2],wr[1]+wr[2]):
            if len(x)!=len(y): bad['attr count']+=1; continue
            for (t,_,d),(t2,_,d2) in zip(x,y):
                M[t][(t2,len(d2)-len(d))]+=1; tot[t]+=1; same[t]+=d==d2
                if len(d)!=len(d2) and t not in ex: ex[t]=(l.split('/')[-1],d.hex(),d2.hex())
    print(bad)
    need=collections.defaultdict(set)
    import glob,os
    for n in ('500','510','520','530','540','550','551'):
        try:
            H,A,E,p=walk(open('out/vfx/beta/11_it00_%s.efx'%n,'rb').read())
            for a in A+E:
                for t,_,d in a: need[t].add((n,len(d)))
        except Exception as e: print(n,'walk failed',e)
    for t in sorted(need): print(t,sorted(need[t])[:4],'| retail mapping',dict(M[t].most_common(4)),'identical %d/%d'%(same[t],tot[t]))
    pickle.dump((dict(M),ex),open('efx_map.pkl','wb'))
