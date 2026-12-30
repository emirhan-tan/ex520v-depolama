# Kaynaklardan tek dosyalik EX520v-Depolama.bat uretir.   python kaynak/derle.py            yaz
#                                                         python kaynak/derle.py --kontrol  yalnizca karsilastir
import hashlib, os, sys
B = os.path.dirname(os.path.abspath(__file__))
CIKTI = os.path.join(B, '..', 'EX520v-Depolama.bat')
oku = lambda *p: open(os.path.join(B, *p), 'rb').read()
BAS = r'''@echo off
rem EX520v Depolama. Kaynak ve yonerge: README.md. Bu dosyanin tamami duz metindir, calistirmadan once okuyabilirsin.
rem GPL-2.0-or-later, garanti yoktur. Copyright (C) 2026 emirhan-tan. Kaynak ve guncel surum: https://github.com/emirhan-tan/ex520v-depolama
setlocal DisableDelayedExpansion
set "EX_DOSYA=%~f0"
set "EX_IS=%~1"
set "EX_KLASOR=%~2"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:EX_DOSYA,[Text.Encoding]::UTF8).Replace([string][char]13,''); $a=$t.IndexOf('#PENCERE'+'-BASLA'); $b=$t.IndexOf('#ROUTER'+'-BASLA'); if($a -lt 0 -or $b -lt $a){'Dosya bozuk, yeniden indir.'; exit 1}; $RouterKodu=$t.Substring($b); . ([scriptblock]::Create($t.Substring($a,$b-$a)))"
pause
exit /b
'''
r = ['#ROUTER-BASLA', '# Router tarafi (busybox sh). Betikleri RAM\'e acar, ozetlerini kontrol eder. Son satiri bilgisayar tarafi ekler.',
     'umask 022; D=/tmp/ex520v-kit; mkdir -p $D && cd $D || exit 1']
ozet = []
for f in sorted(os.listdir(os.path.join(B, 'router'))):
    b = oku('router', f)
    assert b'\r' not in b and b.endswith(b'\n') and max(b) < 128, f
    assert b'\n__SON__\n' not in b and b'#ROUTER' + b'-BASLA' not in b, f
    r += ["cat >%s <<'__SON__'" % f, b.decode()[:-1], '__SON__']
    ozet.append((hashlib.sha256(b).hexdigest(), f))
ko = oku('modul', 'ctrw.ko')
r += ['# ctrw.ko: %d baytlik cekirdek modulu, sekizlik yazimla. Kaynagi: kaynak/modul/ctrw.S' % len(ko), '{']
r += ["printf '%s'" % ''.join('\\%03o' % c for c in ko[i:i + 32]) for i in range(0, len(ko), 32)]
r += ['} >ctrw.ko']
ozet.append((hashlib.sha256(ko).hexdigest(), 'ctrw.ko'))
r += ["sha256sum -c >/tmp/ex520v-kit.log 2>&1 <<'__SON__' || { echo 'DUR: dosyalar router''a bozuk ulasti'; exit 1; }".replace("router''a", 'router tarafina')]
r += ['%s  %s' % o for o in ozet] + ['__SON__', 'chmod 755 *.sh ctl; cd /']
p = oku('pencere.ps1').decode()
assert '\r' not in p and '#ROUTER' + '-BASLA' not in p.replace('asagida #ROUTER-BASLA satirindan', '')
p = p.replace('#ROUTER-BASLA satirindan', 'ROUTER BASLA satirindan')
son = (BAS + '#PENCERE-BASLA\n' + p + '\n' + '\n'.join(r) + '\n').replace('\n', '\r\n').encode('ascii')
if '--kontrol' in sys.argv:
    ayni = open(CIKTI, 'rb').read() == son
    print('AYNI' if ayni else 'FARKLI'); sys.exit(not ayni)
open(CIKTI, 'wb').write(son); print(len(son), 'bayt', hashlib.sha256(son).hexdigest())
