# Runs EX520v-Depolama.bat from start to end against fake routers, one per loopback address, all at the same time.
#   python test/bat_dene.py <NEW work dir, must not exist>        (Windows + Git Bash)
import os, socket, subprocess, sys, threading, time
T = os.path.dirname(os.path.abspath(__file__)); BAT = os.path.join(T, '..', 'EX520v-Depolama.bat')
ANA = os.path.abspath(sys.argv[1]); os.mkdir(ANA)
DASH = os.environ.get('DASH', r'C:\Program Files\Git\usr\bin\dash.exe')
u = lambda p: '/' + p[0].lower() + p[2:].replace('\\', '/')
def dash(sim, kod):
    env = dict(os.environ, SIMK=u(sim), KIT=u(os.path.join(T, '..', 'kaynak', 'router')), MSYS='winsymlinks:nativestrict'.split(':')[0])
    env['PATH'] = os.path.dirname(DASH) + ';' + env['PATH']
    return subprocess.run([DASH, '-c', '. "%s/ortam.sh"; %s' % (u(T), kod)], env=env, capture_output=True, text=True)
KURULU_DEGIL = '''fabrika; kenara "$E"; mkdir -p "$SIMK/tmp/sysinfo" "$SIMK/overlay/upper/root"; echo tplink,ex520v >"$SIMK/tmp/sysinfo/board_name"
for i in 0 1 2 3 5 6 7 8 9; do mkdir -p "$SIMK/sys/class/mtd/mtd$i"; echo "bolum$i" >"$SIMK/sys/class/mtd/mtd$i/name"; echo 0x0 >"$SIMK/sys/class/mtd/mtd$i/flags"; echo "icerik $i" >"$SIMK/dev/mtd${i}ro"; wc -c <"$SIMK/dev/mtd${i}ro" >"$SIMK/sys/class/mtd/mtd$i/size"; done
echo container >"$SIMK/sys/class/mtd/mtd10/name"; head -c 1048576 /dev/urandom >"$SIMK/dev/mtd10ro"; for i in 0 1 2 3 5 6 7 8 9 10; do wc -c <"$SIMK/dev/mtd${i}ro" >"$SIMK/sys/class/mtd/mtd$i/boy"; done; echo "Linux 6.12.108 " >"$SIMK/proc/version"
s sysupgrade 'head -c 3000 /dev/urandom'; s apk 'echo "apk $*"; [ "$1" = add ] && rm -f ${SIMK:?}/say/paketyok; :'; s reboot ': >$SIMK/yeniden\''''.replace("\\''''", "'")
ACIL = 'acil; mkdir -p "$SIMK/tmp/sysinfo"; echo tplink,ex520v >"$SIMK/tmp/sysinfo/board_name"; echo "$NEREDE" >>"$SIMK/acilislar"; [ $NEREDE = ic ] || [ ! -e "$SIMK/overlay/upper/etc/rc.d/S99extroot-ok" ] || ctl oto-onay || :'
def router(ip, sim, bitti, bozuk):
    while not bitti.is_set():
        l = socket.socket(); l.bind((ip, 22)); l.listen(50); l.settimeout(0.3)
        while not bitti.is_set():
            try: l.accept()[0].close()
            except socket.timeout: pass
            if os.path.exists(sim + r'\yeniden'): break
        l.close()
        if bitti.is_set(): return
        time.sleep(1); os.remove(sim + r'\yeniden'); r = dash(sim, ACIL)
        if r.stderr: bozuk.append(r.stderr)
        time.sleep(3)
def dene(no, ad, girdi, hazirla, beklenen, sonuc):
    ip = '127.0.0.%d' % no; sim = os.path.join(ANA, 'sim%d' % no); os.mkdir(sim); yer = os.path.join(ANA, 'yedek %d' % no); os.mkdir(yer)
    r = dash(sim, KURULU_DEGIL + '\n' + hazirla.replace('YER', u(yer))); bozuk = [r.stderr] if r.stderr else []
    cmd = os.path.join(ANA, 'ssh%d.cmd' % no)
    open(cmd, 'w').write('@set "SIMK=%s"\n@set "PATH=%s;%%PATH%%"\n@"%s" "%s/sahte_ssh.sh"\n' % (u(sim), os.path.dirname(DASH), DASH, u(T)))
    bitti = threading.Event(); t = threading.Thread(target=router, args=(ip, sim, bitti, bozuk)); t.start()
    g = '\n'.join([ip] + girdi + ['0', '', '']); bas = time.time()
    try: p = subprocess.run([os.environ['ComSpec'], '/d', '/c', BAT, '', yer], input=g, env=dict(os.environ, EX_SSH=cmd), capture_output=True, text=True, timeout=400); c = p.stdout + p.stderr
    except subprocess.TimeoutExpired as e: c = 'ZAMAN ASIMI\n' + str(e.stdout)
    bitti.set(); t.join()
    open(os.path.join(ANA, 'cikti%d.txt' % no), 'w', encoding='utf-8').write(c + '\n--- hata\n' + '\n'.join(bozuk))
    eksik = [b for b in beklenen if (b[1:] in c) == b.startswith('!')]
    oku = lambda f: open(os.path.join(sim, f)).read().split() if os.path.exists(os.path.join(sim, f)) else []
    hal = dash(sim, 'echo $(ls "$SIMK/vols" 2>/dev/null | grep -v leb) $(cat "$SIMK/overlay/extroot.on" "$SIMK/vols/rootfs_data/extroot.on" 2>/dev/null)').stdout.strip()
    ok = not eksik and (oku('acilislar'), hal) == sonuc
    sonuclar.append(ok); print('%s %s (%d sn)%s' % ('OK  ' if ok else 'FAIL', ad, time.time() - bas, '' if ok else '  eksik=%s acilislar=%s hal=%s' % (eksik, oku('acilislar'), hal)), flush=True)
PROVA = 'echo gun >"YER/prova-tamam.txt"'
STOK = 'app_Wifispot cfg_Wifispot'
sonuclar = []
D = [
 ('kontrol, yedek, 82 MB kurulum', ['1', '2', '4', '1', 'KUR', 'E', '5'], PROVA, ['UYGUN:', 'Yedek tamam', 'BITTI', 'HAL: acik', '!DUR'], (['ic', 'ic', 'extroot', 'extroot'], STOK + ' rootfs_data 3')),
 ('166 MB kurulum, prova atlanarak', ['2', '4', 'PROVASIZ', '2', 'SIL', 'KUR', 'E'], ':', ['BITTI', '!DUR'], (['ic', 'ic', 'extroot', 'extroot'], 'rootfs_data 3')),
 ('kullanici Wi-Fi yok derse geri doner', ['2', '4', '1', 'KUR', 'H', '5'], PROVA, ['Eski depolamaya donuluyor', 'HAL: kapali', '!BITTI'], (['ic', 'ic', 'extroot', 'ic'], STOK + ' extroot')),
 ('yedeksiz kurulum reddedilir', ['4', '1', 'KUR'], PROVA, ['yedek yok', '!BITTI'], ([], STOK)),
 ('kontrol gecmezse kurulum yok', ['2', '1', '4', '1', 'KUR'], PROVA + '; : >"$SIMK/say/kontrol"', ['UYGUN DEGIL', '!BITTI'], ([], STOK)),
 ('SIL yazilmazsa stok veri kalir', ['2', '4', '2', 'sil'], PROVA, ['!BITTI', '!TAMAM kurulum'], ([], STOK)),
 ('kur, kapat, ac, kaldir', ['2', '4', '1', 'KUR', 'E', '6', 'KAPAT', '6', 'AC', '7', 'SIL', '5'], PROVA, ['BITTI', 'TAMAM vazgec', 'TAMAM ac', 'TAMAM kaldir', 'HAL: yok', '!DUR'], (['ic', 'ic', 'extroot', 'extroot', 'ic', 'extroot', 'ic', 'ic'], STOK)),
 ('depo testi bozuk: yarim kalir, kaldirilir, tekrar kurulur', ['2', '4', '1', 'KUR', '5', '7', 'SIL', '5'], PROVA + '; : >"$SIMK/say/bitrot"', ['geri okunan veri farkli', 'HAL: yarim', 'TAMAM kaldir', 'HAL: yok', '!BITTI'], (['ic'], STOK)),
 ('acilis onaylanmazsa bitti demez', ['2', '4', '1', 'KUR', 'E'], PROVA + '; : >"$SIMK/say/no_netifd"', ['sayac sifirlanmadi', '!BITTI'], (['ic', 'ic', 'extroot', 'extroot'], STOK + ' rootfs_data 3')),
 ('baglanti denemede koparsa kaldigi yerden tamamlar', ['2', '4', '1', 'KUR', '5', '6', '4', 'x', 'E', '5'], PROVA + '; : >"$SIMK/say/kopuk"', ['baglanti koptu', 'HAL: deneme', 'Menuden 4 ile tamamla', 'BITTI', 'HAL: acik'], (['ic', 'ic', 'extroot', 'extroot'], STOK + ' rootfs_data 3')),
 ('paket eksikse kurar', ['1', 'PAKET', '1', 'paket'], ': >"$SIMK/say/paketyok"', ['apk add block-mount', 'TAMAM paket', 'UYGUN:', '!UYGUN DEGIL'], ([], STOK)),
 ('yanlis yazilan onay islem yapmaz ama soyler', ['2', '4', '1', 'kur', '5'], PROVA, ['Yazdigin uymadi', 'HAL: yok', '!BITTI'], ([], STOK)),
 ('ayar yedegi bozuksa kurulum yok', ['2', '4', '1', 'KUR'], PROVA + "; s sysupgrade 'head -c 3000 /dev/urandom; exit 1'", ['Ayar yedegi alinamadi', 'yedek yok', '!BITTI'], ([], STOK)),
 ('yeni depoda kontrol gecmezse geri doner', ['2', '4', '1', 'KUR'], PROVA + '; : >"$SIMK/say/dogrula"', ['Bazi kontroller gecmedi', 'TAMAM vazgec', '!BITTI'], (['ic', 'ic', 'extroot', 'ic'], STOK + ' extroot')),
]
ts = [threading.Thread(target=dene, args=(i + 11,) + d) for i, d in enumerate(D)]
for t in ts: t.start()
for t in ts: t.join()
print('HEPSI OK' if len(sonuclar) == len(D) and all(sonuclar) else 'HATA VAR'); sys.exit(not (len(sonuclar) == len(D) and all(sonuclar)))
