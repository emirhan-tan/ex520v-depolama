# Build ctrw.ko (sets MTD_WRITEABLE on the 200 MiB "container" MTD) from the stored machine code of ctrw.S (compare: README).
# python -I ko_yap.py out.ko <any .ko that has an init function, taken from the SAME firmware>
# struct module size, init offset and vermagic are read from that reference module.
import sys,struct
sys.path.insert(0,__file__.replace('\\','/').rsplit('/',1)[0])
from elfdump import load
out,ref=sys.argv[1:3]
NAME=b'ctrw'
# init_module: m=get_mtd_device_nm("container"); if IS_ERR return it; if size!=0xc800000 or flags!=0 -> -EINVAL; else flags=MTD_WRITEABLE; put_mtd_device(m)
code=bytes.fromhex('fd7bbea9fd030091f30b00f90000009000000091000000941f0440b108020054f30300aaa0028012610640f90290a1d23f0002ebc1000054610640b98100003501808052610600b900008052e01b00b9e00313aa00000094e01b40b9f30b40f9fd7bc2a8c0035fd6')
R=[(0x0c,275,'@.rodata.str1.8',0),(0x10,277,'@.rodata.str1.8',0),(0x14,283,'get_mtd_device_nm',0),(0x54,283,'put_mtd_device',0)]
rb,RS,rnm=load(ref); RN={s['name']:s for s in RS}
tm=RN['.gnu.linkonce.this_module']; MS=tm['size']; assert tm['align']==64
rt=RN['.rela.gnu.linkonce.this_module']; rs=RN['.symtab']; INIT=[o for o,inf,ad in struct.iter_unpack('<QQq',rb[rt['off']:rt['off']+rt['size']]) if rnm(RS[rs['link']],struct.unpack_from('<I',rb,rs['off']+24*(inf>>32))[0])=='init_module'][0]
print('struct module',hex(MS),'init @',hex(INIT))
vermagic=[x for x in rb[RN['.modinfo']['off']:][:RN['.modinfo']['size']].split(b'\0') if x.startswith(b'vermagic=')][0]
this=bytearray(MS); this[24:24+len(NAME)]=NAME
strs=b'container\0'
modinfo=b''.join(x+b'\0' for x in (b'license=GPL',b'description=EX520v: make the stock container MTD partition writable',b'depends=',b'name='+NAME,vermagic))
AX,A,WA=6,2,3
secs=[('',0,0,b'',0,0,0,0),
 ('.text',1,AX,b'\xc0\x03\x5f\xd6',0,0,4,0),
 ('.init.text',1,AX,code,0,0,4,0),
 ('.rela.init.text',4,0x40,None,'.symtab','.init.text',8,24),
 ('.rodata.str1.8',1,0x32,strs,0,0,8,1),
 ('.modinfo',1,A,modinfo,0,0,1,0),
 ('.gnu.linkonce.this_module',1,WA,bytes(this),0,0,64,0),
 ('.rela.gnu.linkonce.this_module',4,0x40,None,'.symtab','.gnu.linkonce.this_module',8,24),
 ('.plt',1,AX,b'\0',0,0,1,0),
 ('.init.plt',1,A,b'\0',0,0,1,0),
 ('.text.ftrace_trampoline',1,AX,b'\0',0,0,1,0),
 ('.init.text.ftrace_trampoline',1,A,b'\0',0,0,1,0),
 ('.symtab',2,0,None,'.strtab',None,8,24),
 ('.strtab',3,0,None,0,0,1,0),
 ('.shstrtab',3,0,None,0,0,1,0)]
ix={s[0]:i for i,s in enumerate(secs)}
strtab=b'\0'; 
def st(n):
    global strtab
    o=len(strtab); strtab+=n+b'\0'; return o
syms=[struct.pack('<IBBHQQ',0,0,0,0,0,0),
 struct.pack('<IBBHQQ',0,3,0,ix['.rodata.str1.8'],0,0),
 struct.pack('<IBBHQQ',st(b'$x'),0,0,ix['.init.text'],0,0)]
local=len(syms); si={'@.rodata.str1.8':1}
for n,inf,shn,sz in (('init_module',0x12,ix['.init.text'],len(code)),('__this_module',0x11,ix['.gnu.linkonce.this_module'],MS),('get_mtd_device_nm',0x10,0,0),('put_mtd_device',0x10,0,0)):
    si[n]=len(syms); syms.append(struct.pack('<IBBHQQ',st(n.encode()),inf,0,shn,0,sz))
rela=b''.join(struct.pack('<QQq',o,si[n]<<32|t,ad) for o,t,n,ad in R)
relm=struct.pack('<QQq',INIT,si['init_module']<<32|257,0)
shstr=b'\0'; so=[]
for s in secs: 
    if not s[0]: so.append(0); continue
    so.append(len(shstr)); shstr+=s[0].encode()+b'\0'
fill={'.rela.init.text':rela,'.rela.gnu.linkonce.this_module':relm,'.symtab':b''.join(syms),'.strtab':strtab,'.shstrtab':shstr}
body=bytearray(64); H=[]
for i,(n,t,f,d,l,inf,al,es) in enumerate(secs):
    if not n: H.append(bytes(64)); continue
    d=fill.get(n,d); al=max(al,1)
    while len(body)%al: body+=b'\0'
    l=ix[l] if isinstance(l,str) else l; inf=ix[inf] if isinstance(inf,str) else (local if n=='.symtab' else inf)
    H.append(struct.pack('<IIQQQQIIQQ',so[i],t,f,0,len(body),len(d),l,inf,al,es)); body+=d
while len(body)%8: body+=b'\0'
sh=len(body); body+=b''.join(H)
body[:64]=struct.pack('<16sHHIQQQIHHHHHH',rb[:16],1,183,1,0,0,sh,struct.unpack_from('<I',rb,0x30)[0],64,0,0,64,len(secs),ix['.shstrtab'])
open(out,'wb').write(body); print('yazildi',out,len(body),'code',code.hex())
