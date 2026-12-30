import sys,struct
def load(p):
    b=open(p,'rb').read()
    shoff=struct.unpack_from('<Q',b,0x28)[0]; shnum,shstr=struct.unpack_from('<HH',b,0x3c)
    S=[]
    for i in range(shnum):
        n,t,fl,ad,off,sz,ln,inf,al,es=struct.unpack_from('<IIQQQQIIQQ',b,shoff+64*i)
        S.append(dict(i=i,n=n,type=t,flags=fl,addr=ad,off=off,size=sz,link=ln,info=inf,align=al,ent=es))
    st=S[shstr]
    nm=lambda t,o:b[t['off']+o:b.index(b'\0',t['off']+o)].decode()
    for s in S: s['name']=nm(st,s['n'])
    return b,S,nm
if __name__=='__main__':
    for p in sys.argv[1:]:
        b,S,nm=load(p)
        print('==',p.split('/')[-1],len(b),'ehdr',b[:64].hex())
        for s in S: print(' %2d %-34s type=%d fl=%x off=%x size=%x link=%d info=%d al=%d ent=%d'%(s['i'],s['name'],s['type'],s['flags'],s['off'],s['size'],s['link'],s['info'],s['align'],s['ent']))
        sym=[s for s in S if s['type']==2][0]; stt=S[sym['link']]
        syms=[]
        for i in range(sym['size']//24):
            n,inf,oth,shn,val,sz=struct.unpack_from('<IBBHQQ',b,sym['off']+24*i)
            syms.append((nm(stt,n),inf,oth,shn,val,sz)); print('   sym%2d'%i,syms[-1])
        for s in S:
            if s['type']==4:
                for i in range(s['size']//24):
                    o,inf,ad=struct.unpack_from('<QQq',b,s['off']+24*i)
                    print('   rel',s['name'],hex(o),'type',inf&0xffffffff,'sym',syms[inf>>32][0] or 'sec%d'%syms[inf>>32][3],ad)
            if s['name']=='.modinfo': print('   modinfo',b[s['off']:s['off']+s['size']].split(b'\0'))
        print('   sig?',b'~Module signature' in b)
