@echo off
rem EX520v Depolama. Kaynak ve yonerge: README.md. Bu dosyanin tamami duz metindir, calistirmadan once okuyabilirsin.
rem GPL-2.0-or-later, garanti yoktur. Copyright (C) 2026 emirhan-tan. Kaynak ve guncel surum: https://github.com/emirhan-tan/ex520v-depolama
setlocal DisableDelayedExpansion
set "EX_DOSYA=%~f0"
set "EX_IS=%~1"
set "EX_KLASOR=%~2"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:EX_DOSYA,[Text.Encoding]::UTF8).Replace([string][char]13,''); $a=$t.IndexOf('#PENCERE'+'-BASLA'); $b=$t.IndexOf('#ROUTER'+'-BASLA'); if($a -lt 0 -or $b -lt $a){'Dosya bozuk, yeniden indir.'; exit 1}; $RouterKodu=$t.Substring($b); . ([scriptblock]::Create($t.Substring($a,$b-$a)))"
pause
exit /b
#PENCERE-BASLA
# ---- Bilgisayar tarafi (PowerShell). Router tarafi asagida ROUTER BASLA satirindan sonra. ----
$ErrorActionPreference = 'Stop'
$Host.UI.RawUI.WindowTitle = 'EX520v Depolama'
$Klasor = if ($env:EX_KLASOR) { $env:EX_KLASOR } else { Join-Path $env:USERPROFILE 'EX520v-yedek' }
$Ssh = "$env:SystemRoot\System32\OpenSSH\ssh.exe"
if ($env:EX_SSH) { $Ssh = $env:EX_SSH }   # yalnizca test/ icin
elseif (-not (Test-Path $Ssh)) { $Ssh = Get-Command ssh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source }
$Net = 'var'

function Bilgi($m) { Write-Host $m }
function Iyi($m) { Write-Host $m -ForegroundColor Green }
function Uyari($m) { Write-Host $m -ForegroundColor Yellow }
function Dur($m) { throw "DUR: $m" }
function OnayIste($metin, $kelime) {
    Uyari $metin
    $y = Read-Host "Kabul ediyorsan $kelime yaz, vazgecmek icin Enter"
    if ($y -ceq $kelime) { return $true }
    if ($y) { Uyari "Yazdigin uymadi, islem yapilmadi. Buyuk harfle ve Turkce harf kullanmadan aynen yaz: $kelime" }
    return $false
}

# ---- router'a baglanma ----
# Her komutta asagidaki router betikleri de gonderilir: router'in RAM'ine (/tmp) acilir, ozetleri kontrol edilir, sonra komut calisir.
function Router([string]$Komut, [string]$Dosya = '', [switch]$Sessiz) {
    [IO.File]::WriteAllText("$Klasor\gonder.sh", $RouterKodu + "`n" + $Komut + "`n", (New-Object Text.UTF8Encoding($false)))
    $c = '@"' + $Ssh + '" -T -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=known_hosts -o ConnectTimeout=8 -o ServerAliveInterval=15 -o LogLevel=ERROR root@' + $script:Hedef + ' "sh -s" <gonder.sh'
    if ($Dosya) { $c += ' >' + $Dosya }
    [IO.File]::WriteAllText("$Klasor\gonder.cmd", $c + "`r`n", [Text.Encoding]::Default)
    $satir = @(& $env:ComSpec /d /c .\gonder.cmd | ForEach-Object { if (-not $Sessiz) { Write-Host "  $_" }; "$_" })
    $script:Kod = $LASTEXITCODE
    if ($script:Kod -in 255, -1) {
        Dur "Router'a baglanilamadi ya da baglanti koptu ($script:Hedef). Adres ve sifre dogru mu, SSH acik mi? Router'i sifirladiysan $Klasor\known_hosts dosyasini sil."
    }
    return ,$satir
}
function RouterTamam([string]$Komut, [string]$Beklenen) {
    $s = Router $Komut
    if ($s.Count -eq 0 -or $s[-1] -notlike $Beklenen) { Dur 'Router beklenen cevabi vermedi, yukaridaki satirlara bak.' }
}
function KapiAcik {
    $t = New-Object Net.Sockets.TcpClient
    try { $b = $t.BeginConnect($script:Hedef, 22, $null, $null); return ($b.AsyncWaitHandle.WaitOne(1500) -and $t.Connected) } catch { return $false } finally { $t.Close() }
}
function YenidenBaslat {
    Bilgi 'Router yeniden basliyor, internet kisa sure kesilecek. Pencereyi kapatma...'
    [void](Router 'sync; (sleep 2; reboot) >/dev/null 2>&1 </dev/null & exit 0')
    $son = (Get-Date).AddSeconds(120)
    while (KapiAcik) { if ((Get-Date) -gt $son) { Dur 'Router kapanmadi.' }; Start-Sleep -Milliseconds 500 }
    $son = (Get-Date).AddMinutes(5)
    while (-not (KapiAcik)) {
        if ((Get-Date) -gt $son) { Dur "Router 5 dakikada geri gelmedi. Fisini cek, 10 saniye bekle, tak. Yine gelmezse menuden 8." }
        Write-Host -NoNewline '.'; Start-Sleep -Seconds 2
    }
    if (-not $env:EX_SSH) { Start-Sleep -Seconds 20 }   # servisler otursun
    Write-Host ''; Iyi 'Router geri geldi.'
}
function Hal { $s = Router 'exec sh /tmp/ex520v-kit/durum.sh'; if ($s.Count -and $s[0] -match '^HAL: (\w+)$') { return $Matches[1] }; Dur 'Durum okunamadi.' }

# ---- 1 kontrol ----
function Kontrol {
    $s = Router 'exec sh /tmp/ex520v-kit/kontrol.sh' -Sessiz
    if ($s -contains 'INFO PAKET-YOK block-mount') {
        if (OnayIste 'OpenWrt''nin kendi paketi block-mount eksik (v1.0.0 icinde gelmez). Router internete bagliyken paket deposundan kurulacak.' 'PAKET') {
            RouterTamam 'apk update; apk add block-mount && echo TAMAM paket' 'TAMAM paket'
            $s = Router 'exec sh /tmp/ex520v-kit/kontrol.sh' -Sessiz
        }
    }
    $s | Where-Object { $_ -match '^(BAD|INFO)' } | ForEach-Object { Write-Host "  $_" }
    $script:Net = if (($s -join ' ') -match 'wan_up=1 internet=y') { 'var' } else { 'yok' }
    if ($s.Count -and $s[-1] -eq 'SONUC: 0 BAD') { Iyi "UYGUN: $(@($s -match '^OK').Count) kontrolun hepsi gecti."; return $true }
    Uyari 'UYGUN DEGIL: BAD satirlari farkli olan yerleri gosteriyor. Hicbir sey yazilmadi, kurulum bu haliyle calismaz.'
    return $false
}

# ---- 2 yedek ----
function Yedekle {
    $s = Router 'exec sh /tmp/ex520v-kit/yedek.sh liste' -Sessiz
    if ($s.Count -eq 0 -or $s[-1] -ne 'TAMAM liste') { Dur 'Bolum listesi alinamadi.' }
    $parca = @($s | ForEach-Object { if ($_ -match '^PARCA mtd(\d+) ([\w-]+) (\d+) ([0-9a-f]{64})$') { [pscustomobject]@{ Ad = "mtd$($Matches[1])_$($Matches[2]).bin"; Bolum = $Matches[2]; Boy = [long]$Matches[3]; Ozet = $Matches[4] } } })
    $toplam = ($parca | Measure-Object Boy -Sum).Sum
    if ((New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($Klasor))).AvailableFreeSpace -lt 3 * $toplam) { Dur "Diskte yeterli bos yer yok ($Klasor)." }
    $ad = 'yedek-' + (Get-Date -Format 'yyyyMMdd-HHmmss'); $yer = "$Klasor\$ad"; [void](New-Item -ItemType Directory $yer)
    Bilgi "$($parca.Count) bolum, $([math]::Round($toplam / 1MB)) MB indiriliyor..."
    [void](Router 'exec sh /tmp/ex520v-kit/yedek.sh akis' "$ad\akis.tmp")
    if ((Get-Item "$yer\akis.tmp").Length -ne $toplam) { Dur 'Yedek eksik indi, tekrar dene.' }
    $g = [IO.File]::OpenRead("$yer\akis.tmp"); $tampon = New-Object byte[] 1MB
    try {
        foreach ($p in $parca) {
            $c = [IO.File]::Create("$yer\$($p.Ad)"); $kalan = $p.Boy
            try { while ($kalan -gt 0) { $n = $g.Read($tampon, 0, [int][math]::Min($kalan, $tampon.Length)); if ($n -le 0) { Dur 'Yedek bolunemedi.' }; $c.Write($tampon, 0, $n); $kalan -= $n } } finally { $c.Close() }
            if ((Get-FileHash "$yer\$($p.Ad)" -Algorithm SHA256).Hash -ne $p.Ozet) { Dur "$($p.Ad) router'dakiyle ayni degil, tekrar dene." }
            Bilgi "  AYNI  $($p.Ad)"
        }
    } finally { $g.Close() }
    Remove-Item "$yer\akis.tmp"
    [IO.File]::WriteAllLines("$yer\SHA256SUMS", [string[]]($parca | ForEach-Object { "$($_.Ozet) *$($_.Ad)" }))
    [void](Router 'exec sh /tmp/ex520v-kit/yedek.sh ayar' "$ad\ayar.tmp")
    if ($script:Kod -ne 0 -or (Get-Item "$yer\ayar.tmp").Length -lt 1000) { Dur 'Ayar yedegi alinamadi, bu yedek kullanilmayacak. Tekrar dene.' }
    Rename-Item "$yer\ayar.tmp" 'ayar-yedek.tar.gz'
    Iyi "Yedek tamam: $yer"
    Uyari 'Bu klasorde Wi-Fi sifren ve cihazina ozel bilgiler var. Silme, kimseyle paylasma, GitHub''a yukleme.'
    if (-not ($parca | Where-Object { $_.Bolum -eq 'container' })) { Uyari 'Yeni depo kullanimda oldugu icin container bolumu yedege girmedi.' }
}
# container bolumunun bugunku haline ait, hala saglam bir yedek var mi
function UygunYedek {
    $s = Router 'exec sh /tmp/ex520v-kit/yedek.sh ozet' -Sessiz
    if ($s.Count -eq 0 -or $s[-1] -notmatch '^OZET ([0-9a-f]{64})$') { Dur 'Bolum ozeti alinamadi.' }
    $o = $Matches[1]
    foreach ($d in @(Get-ChildItem $Klasor -Directory -Filter 'yedek-*')) {
        $f = "$($d.FullName)\mtd10_container.bin"
        if ((Test-Path $f) -and (Test-Path "$($d.FullName)\ayar-yedek.tar.gz") -and (Get-FileHash $f -Algorithm SHA256).Hash -eq $o) { Bilgi "Yedek uygun: $($d.FullName)"; return $o }
    }
    return ''
}

# ---- 3 ve 8 failsafe (OpenWrt kurtarma kipi) ----
function Failsafe([string]$Is) {
    $ben = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $ben.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Bilgi 'Kablolu kartin adresi gecici olarak degisecegi icin Windows izin soracak. Islem yeni pencerede surecek.'
        Start-Process $env:ComSpec -Verb RunAs -Wait -ArgumentList ('/c ""' + $env:EX_DOSYA + '" ' + $Is + ' "' + $Klasor + '""')
        return
    }
    $kart = @(Get-NetAdapter -Physical | Where-Object { $_.MediaType -eq '802.3' })
    if ($kart.Count -eq 0) { Dur 'Kablolu ag karti bulunamadi.' }
    $no = $kart[0].ifIndex
    if ($kart.Count -gt 1) {
        $kart | Format-Table ifIndex, Name, InterfaceDescription, Status | Out-Host
        $no = [int](Read-Host 'EX520v hangi karta bagli? ifIndex numarasini yaz')
        if ($kart.ifIndex -notcontains $no) { Dur 'Boyle bir kart yok.' }
    }
    # 192.168.1.222 = bu aracin yarida kapatilmis onceki denemesinden kalan adres
    $elle = @(Get-NetIPAddress -InterfaceIndex $no -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.PrefixOrigin -eq 'Manual' }).IPAddress -join ' '
    if ((Get-NetIPInterface -InterfaceIndex $no -AddressFamily IPv4).Dhcp -ne 'Enabled' -and $elle -ne '192.168.1.222') { Dur 'Bu kartta elle girilmis bir adres var, bozmamak icin dokunmuyorum. Once "otomatik adres al" yap.' }
    $kapi = '[ $(cat /tmp/sysinfo/board_name) = tplink,ex520v ] || { echo YANLIS-CIHAZ; exit 9; }; [ -e /tmp/failsafe ] || { echo Router normal acik, kurtarma kipinde degil. 2. adimdan tekrarla.; exit 9; }; mkdir -p /tmp/i; mount -t ubifs ubi0:rootfs_data /tmp/i || { echo BAGLANAMADI; exit 8; }; '
    $bitir = 'sync; umount /tmp/i; (sleep 2; reboot -f) >/dev/null 2>&1 </dev/null & exit 0'
    if ($Is -eq 'prova') { $is2 = 'ls /tmp/i/upper/etc/config/network && echo ISLEM-TAMAM; ' }
    else { $is2 = 'rm -f /tmp/i/extroot.on /tmp/i/extroot.try; [ ! -e /tmp/i/extroot.on ] && echo ISLEM-TAMAM; ' }
    $arg = @('-n', '-b', '192.168.1.222', '-o', 'StrictHostKeyChecking=no', '-o', 'UserKnownHostsFile=NUL', '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=3', '-o', 'LogLevel=ERROR', 'root@192.168.1.1', ($kapi + $is2 + $bitir))
    $tamam = $false; $onceki = ''
    try {
        netsh interface ipv4 set address name=$no source=static address=192.168.1.222 mask=255.255.255.0 | Out-Null
        Bilgi ''
        Bilgi '1) Bilgisayarin kablosu router''in LAN1 yuvasinda olsun.'
        Bilgi '2) Router''in fisini cek, 10 saniye bekle, tak.'
        Bilgi '3) Hemen WPS dugmesine saniyede iki kez bas-cek yap. RESET''E BASMA, fabrika ayarina dondurur.'
        Bilgi '4) Turuncu internet isigi hizli yanip sonunce birak. 40 saniyede olmazsa 2. adimdan tekrarla.'
        Uyari 'Bu pencereyi X ile kapatma, yoksa kablolu internetin kapali kalir. Vazgecmek icin Ctrl+C.'
        Bilgi ''
        $son = (Get-Date).AddMinutes(8)
        while (-not $tamam -and (Get-Date) -lt $son) {
            $ErrorActionPreference = 'Continue'
            $c = @(& $Ssh @arg 2>$null) -join "`n"
            $ErrorActionPreference = 'Stop'
            if ($c -and $c -ne $onceki) { Write-Host $c; $onceki = $c }
            if ($c -match 'ISLEM-TAMAM') { $tamam = $true } else { Write-Host -NoNewline '.'; Start-Sleep -Seconds 2 }
        }
    } finally { netsh interface ipv4 set address name=$no source=dhcp | Out-Null }
    Write-Host ''
    if ($tamam) {
        if ($Is -eq 'prova') { [IO.File]::WriteAllText("$Klasor\prova-tamam.txt", (Get-Date -Format 'yyyy-MM-dd HH:mm')) }
        Iyi 'SONUC: TAMAM. Router kendiliginden yeniden basliyor, 2-3 dakika bekle.'
    } else { Uyari 'SONUC: BASARISIZ. Kurtarma kipi acilmadi. Fisi cekip dugmeye basmadan takarsan router normal acilir.' }
}

# ---- 4 kurulum ----
function Kur {
    $h = Hal
    if ($h -eq 'deneme') { Tamamla; return }
    if ($h -ne 'yok') { Dur "Kurulum icin uygun durum degil ($h). Zaten kuruluysa menuden 6, yarim kaldiysa once 7." }
    if (-not (Kontrol)) { return }
    $ozet = UygunYedek
    if (-not $ozet) { Dur 'Bu router''in su anki haline ait yedek yok. Once menuden 2.' }
    if (Test-Path "$Klasor\prova-tamam.txt") { Bilgi "Kurtarma provasi yapilmis: $([IO.File]::ReadAllText("$Klasor\prova-tamam.txt"))" }
    elseif (-not (OnayIste 'Kurtarma provasi yapilmamis (menu 3). Bir sey ters giderse kurtarma yolunun calistigini bilmiyor olacaksin.' 'PROVASIZ')) { return }
    Bilgi ''
    Bilgi '  1) yaklasik  82 MB: TP-Link verisine dokunulmaz (onerilen; gercek cihazda henuz denenmedi)'
    Bilgi '  2) yaklasik 166 MB: TP-Link''in app_Wifispot ve cfg_Wifispot birimleri KALICI olarak silinir'
    $b = Read-Host 'Boyut (1 veya 2)'
    if ($b -eq '1') { $komut = "kurulum.sh yan $ozet" }
    elseif ($b -eq '2') {
        if (-not (OnayIste 'Orijinal yazilimda root erisimini acan parca bu veride olabilir. Silinirse orijinal yazilimdan OpenWrt''ye donmek zorlasir, seri kablo gerekebilir.' 'SIL')) { return }
        $komut = "kurulum.sh tam $ozet STOK-VERISI-SILINSIN"
    } else { return }
    if (-not (OnayIste 'Router 4 kez yeniden baslayacak, her seferinde internet kesilecek. Is bitene kadar fisi cekme.' 'KUR')) { return }

    Iyi "`n[1/5] Depo aciliyor, sinaniyor ve sistem kopyalaniyor"
    RouterTamam "exec sh /tmp/ex520v-kit/$komut" 'TAMAM kurulum'
    Iyi "`n[2/5] Acilis betigi deneniyor (yeni depo kapali)"
    YenidenBaslat; RouterTamam 'exec sh /tmp/ex520v-kit/asama.sh kuru1' 'TAMAM kuru1'
    Iyi "`n[3/5] Otomatik geri donus deneniyor"
    YenidenBaslat; RouterTamam 'exec sh /tmp/ex520v-kit/asama.sh kuru2' 'TAMAM kuru2'
    Iyi "`n[4/5] Yeni depoyla ilk acilis"
    YenidenBaslat; Tamamla
}
# deneme acilisindan sonrasi; pencere yarida kapandiysa menu 4 buradan devam eder
function Tamamla {
    $s = Router ('exec sh /tmp/ex520v-kit/asama.sh deneme' + $(if ($Net -eq 'yok') { ' internetsiz' }))
    $uygun = $s.Count -and $s[-1] -eq 'SONUC: 0 BAD'
    if ($uygun) {
        # beklerken basilmis tuslar cevap sayilmasin
        while (-not [Console]::IsInputRedirected -and [Console]::KeyAvailable) { [void][Console]::ReadKey($true) }
        do { $e = Read-Host 'Kontroller gecti. Telefondan Wi-Fi ve interneti dene. Calisiyor mu? (E/H)' } until ($e -match '^[eEhH]')
        $uygun = $e -match '^[eE]'
    } else { Uyari 'Bazi kontroller gecmedi.' }
    if (-not $uygun) {
        Uyari 'Eski depolamaya donuluyor.'
        RouterTamam 'exec sh /tmp/ex520v-kit/asama.sh vazgec' 'TAMAM vazgec'
        YenidenBaslat; [void](Hal); return
    }
    Iyi "`n[5/5] Kalici yapiliyor"
    RouterTamam 'exec sh /tmp/ex520v-kit/asama.sh kalici' 'TAMAM kalici'
    YenidenBaslat; RouterTamam 'exec sh /tmp/ex520v-kit/asama.sh son' 'TAMAM son'
    Iyi "`nBITTI. Router yeni depoyla calisiyor. OpenWrt'yi guncellemeden once README'deki uyariyi oku."
}

# ---- 6 ac/kapat, 7 kaldir ----
function AcKapat {
    switch (Hal) {
        'acik' {
            if (-not (OnayIste 'Router eski kucuk depolamaya ve KURULUM GUNUNDEKI ayarlara doner. Yeni depodaki veriler silinmez.' 'KAPAT')) { return }
            RouterTamam 'exec sh /tmp/ex520v-kit/asama.sh vazgec' 'TAMAM vazgec'; YenidenBaslat; [void](Hal)
        }
        'kapali' {
            if (-not (OnayIste 'Router yeni depoya ve oradaki ayarlara gecer.' 'AC')) { return }
            RouterTamam 'exec sh /tmp/ex520v-kit/asama.sh ac' 'TAMAM ac'; YenidenBaslat; [void](Hal)
        }
        'deneme' { Uyari 'Kurulum deneme acilisinda kalmis. Menuden 4 ile tamamla.' }
        default { Uyari 'Acilip kapatilacak bir kurulum yok.' }
    }
}
function Kaldir {
    $h = Hal
    if ($h -eq 'yabanci') { return }
    if (-not (OnayIste 'Yeni depo, icindeki BUTUN paketler ve ayarlarla birlikte silinir. Router kurulum gunundeki ayarlara doner. Once menuden 2 ile ayar yedegi alman iyi olur.' 'SIL')) { return }
    if ($h -in 'acik', 'deneme') { RouterTamam 'exec sh /tmp/ex520v-kit/asama.sh vazgec' 'TAMAM vazgec'; YenidenBaslat }
    RouterTamam 'exec sh /tmp/ex520v-kit/kaldir.sh HEPSINI-SIL' 'TAMAM kaldir'
    YenidenBaslat; [void](Hal)
}

# ---- baslangic ----
try {
    if (-not $Ssh) { Dur 'Windows OpenSSH istemcisi yok. Ayarlar > Uygulamalar > Istege bagli ozellikler > OpenSSH Istemcisi.' }
    if (-not (Test-Path $Klasor)) { [void](New-Item -ItemType Directory $Klasor) }
    Set-Location $Klasor; [Environment]::CurrentDirectory = $Klasor
    if ($env:EX_IS -eq 'prova' -or $env:EX_IS -eq 'kurtar') { Failsafe $env:EX_IS; return }

    Iyi 'EX520v Depolama: OpenWrt''nin 13 MB''lik alanini 82 veya 166 MB yapar'
    Bilgi 'Yalnizca TP-Link EX520v + yibudak/ex520v-openwrt v1.0.0 icindir. Sorumluluk sende, once README''yi oku.'
    $on = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Where-Object { $_.NextHop -ne '0.0.0.0' } | Sort-Object RouteMetric | Select-Object -First 1 -ExpandProperty NextHop
    if (Test-Path "$Klasor\hedef.txt") { $on = [IO.File]::ReadAllText("$Klasor\hedef.txt").Trim() }
    if (-not $on) { $on = '192.168.1.1' }
    $Hedef = Read-Host "EX520v'nin adresi [$on]"
    if (-not $Hedef) { $Hedef = $on }
    if ($Hedef -notmatch '^\d{1,3}(\.\d{1,3}){3}$') { Dur 'Adres 192.168.1.1 gibi olmali.' }
    [IO.File]::WriteAllText("$Klasor\hedef.txt", $Hedef)
    Bilgi "Router root sifresi sorarsa yaz; her adimda yeniden sorabilir. Yedekler: $Klasor"
    while ($true) {
        Bilgi ''
        Bilgi '  1) Uygun mu diye bak (hicbir sey degistirmez)'
        Bilgi '  2) Yedek al (yaklasik 345 MB)'
        Bilgi '  3) Kurtarma provasi yap'
        Bilgi '  4) KUR'
        Bilgi '  5) Durum'
        Bilgi '  6) Yeni depoyu kapat / ac'
        Bilgi '  7) Tamamen kaldir'
        Bilgi '  8) ACIL: router acilmiyorsa kurtar'
        Bilgi '  0) Cikis'
        $sec = Read-Host 'Secim'
        try {
            switch ($sec) {
                '1' { if ((Hal) -ne 'yok') { Uyari 'Kurulum zaten var ya da yarim; bu kontrol yalnizca ilk kurulum icindir.' } else { [void](Kontrol) } }
                '2' { Yedekle }
                '3' { Failsafe 'prova' }
                '4' { Kur }
                '5' { [void](Hal) }
                '6' { AcKapat }
                '7' { Kaldir }
                '8' { Failsafe 'kurtar' }
                '0' { return }
            }
        } catch { Write-Host "$_" -ForegroundColor Red }
    }
} catch { Write-Host "$_" -ForegroundColor Red }

#ROUTER-BASLA
# Router tarafi (busybox sh). Betikleri RAM'e acar, ozetlerini kontrol eder. Son satiri bilgisayar tarafi ekler.
umask 022; D=/tmp/ex520v-kit; mkdir -p $D && cd $D || exit 1
cat >asama.sh <<'__SON__'
#!/bin/sh
# Checks between the restarts. asama.sh kuru1|kuru2|deneme [internetsiz]|kalici|son|vazgec
K=/lib/extroot; . $K/common.sh
T=/root/ex520v-sinama
die() { echo "DUR: $*"; exit 1; }
son() { dmesg | grep 'ctroot:' | tail -n 1 | sed 's/.*ctroot: //'; }
case "$1" in
kuru1)	# the wrapper ran at boot, stored the attempt and stopped
	[ "$(son)" = "dry run, attempt 1 recorded -> internal overlay" ] && ic_katman || die "acilis betigi beklendigi gibi calismadi: $(son)" ;;
kuru2)	# the boot was left unconfirmed on purpose, so this one had to be skipped
	[ "$(son)" = "SKIPPED, 1 unfinished boot(s), limit 1 -> internal overlay" ] && ic_katman || die "otomatik geri donus calismadi: $(son)"
	# the whole mount path once, while the router keeps running on the old storage
	$K/ctl dene || die "ayar yazilamadi"
	PREINIT=1 /overlay/upper/sbin/block extroot || { $K/ctl kapat; die "depo baglanamadi: $(son)"; }
	grep -q '^ubi[0-9]*:extroot /tmp/extroot/overlay ubifs ' /proc/mounts && umount /tmp/extroot/overlay || { $K/ctl kapat; die "depo yanlis yere baglandi"; }
	$K/ctl dene || die "ayar yazilamadi" ;;
deneme) sh $K/dogrula.sh "$2"; exit 0 ;;
kalici)
	on_extroot || die "router su an eski depolamada"
	dd if=/dev/urandom of=$T.bin bs=1M count=16 2>/dev/null && sha $T.bin >$T.txt && sync || die "sinama dosyasi yazilamadi"
	$K/ctl onayla && $K/ctl kalici || die "kalici yapilamadi" ;;
son)
	on_extroot || die "router eski depolamada acildi: $(son)"
	[ -s $T.txt ] && [ "$(sha $T.bin)" = "$(cat $T.txt)" ] || die "sinama dosyasi degismis"
	rm -f $T.bin $T.txt
	i=0; while [ $i -lt 40 ]; do $K/ctl durum | grep -q 'bitmemis acilis: 0$' && break; sleep 5; i=$((i + 1)); done
	$K/ctl durum; [ $i -lt 40 ] || die "acilis onaylanmadi, sayac sifirlanmadi" ;;
vazgec) $K/ctl kapat || die "kapatilamadi" ;;
ac) $K/ctl kalici || die "acilamadi" ;;
*) die "kullanim: asama.sh kuru1|kuru2|deneme|kalici|son|vazgec|ac" ;;
esac
echo "TAMAM $1"
__SON__
cat >birim.sh <<'__SON__'
#!/bin/sh
# birim.sh yan                       = volume "extroot" in the free space of container, stock volumes stay
# birim.sh tam STOK-VERISI-SILINSIN  = delete the two stock volumes first, use the whole partition
# Then proves the area with a 32 MiB write, detach, attach and read back.
K="${0%/*}"; . "$K/common.sh"
T=/tmp/ctroot.t
die() { echo "DUR: $*"; umount $T 2>/dev/null; exit 1; }
case "$1 $2" in "yan ") N=375 ;; "tam STOK-VERISI-SILINSIN") N=748 ;; *) die "kullanim: birim.sh yan | birim.sh tam STOK-VERISI-SILINSIN" ;; esac
ic_katman || die "ic katmanda calismiyor"
bagla() {
	open_container || die "$CT_ERR"
	U=$CT_UBI; S=/sys/class/ubi/ubi$U
	[ -n "$U" ] && [ "$(cat $S/mtd_num)" = "$(mtd_of container)" ] || die "yanlis UBI aygiti"
	bekle /dev/ubi$U || die "/dev/ubi$U yok"
}
bagla
ad="$(cat ${S}_*/name 2>/dev/null | sort | tr '\n' ' ')"
case "$1:$ad" in "yan:app_Wifispot cfg_Wifispot "|"yan:"|"tam:app_Wifispot cfg_Wifispot "|"tam:cfg_Wifispot "|"tam:") ;; *) die "beklenmeyen birimler: $ad" ;; esac
if [ "$1" = tam ]; then
	for v in app_Wifispot cfg_Wifispot; do if has_vol $U $v; then ubirmvol /dev/ubi$U -N $v || die "$v silinemedi"; fi; done
fi
[ "$(cat $S/avail_eraseblocks)" -ge $((N + 4)) ] || die "bos blok az: $(cat $S/avail_eraseblocks)"
ubimkvol /dev/ubi$U -N extroot -S $N || die "birim olusturulamadi"
has_vol $U extroot || die "birim gorunmuyor"
mkdir -p $T
mount -t ubifs -o noatime ubi$U:extroot $T || die "ilk baglama"
dd if=/dev/urandom of=$T/deneme.bin bs=1M count=32 2>/dev/null || die "yazma"
sync; a="$(sha $T/deneme.bin)"; [ ${#a} = 64 ] || die "ozet alinamadi"
umount $T && ubidetach -m "$(mtd_of container)" || die "ayrilamadi"
[ ! -e $S ] || die "ubi$U hala bagli"
bagla
mount -t ubifs -o noatime ubi$U:extroot $T || die "ikinci baglama"
[ "$(sha $T/deneme.bin)" = "$a" ] || die "geri okunan veri farkli"
rm $T/deneme.bin; sync; df -h $T; umount $T || die "umount"
for v in ${S}_*; do echo "${v##*/} $(cat $v/name) reserved=$(cat $v/reserved_ebs) upd_marker=$(cat $v/upd_marker) corrupted=$(cat $v/corrupted)"; done
echo "TAMAM birim ubi$U"
__SON__
cat >block-wrapper.sh <<'__SON__'
#!/bin/sh
# ctroot: installed as /sbin/block in the INTERNAL overlay only. mount_root runs it in preinit as
# /tmp/overlay/upper/sbin/block extroot. Exit code != 0 always means "keep using the internal overlay".
# <internal overlay>/extroot.on: kuru = count and stop, 1 = trial (one strike), 3 = permanent (three strikes)
B=""; case "$0" in */sbin/block) B="${0%/sbin/block}" ;; esac
K="$B/lib/extroot"
if [ "$1" != extroot ] || [ -z "$PREINIT" ]; then
	# exec keeps the PID: seeing our own PID here means "block" is this script again, not the real program
	[ "$CTROOT_PID" != "$$" ] || { echo "ctroot: $K/block is not the real program" >&2; exit 126; }
	export CTROOT_PID=$$
	exec "$K/block" "$@"
fi
. "$K/common.sh"
O="${B%/upper}"; M=/tmp/extroot/overlay
off() { say "$* -> internal overlay"; exit 1; }
mode="$(cat "$O/extroot.on" 2>/dev/null)"
case "$mode" in kuru) max=1 ;; 1|3) max=$mode ;; *) off "not enabled" ;; esac
id="$(rom_id)"
[ -n "$id" ] && [ "$id" = "$(cat "$K/rom-id")" ] || off "firmware changed"
n="$(cat "$O/extroot.try" 2>/dev/null)"; case "$n" in ''|*[!0-9]*) n=0 ;; esac
[ "$n" -lt "$max" ] || off "SKIPPED, $n unfinished boot(s), limit $max"
# stored before anything risky: if this boot hangs or crashes, the next one sees it
n=$((n + 1)); yaz "$O/extroot.try" "$n" || off "cannot record the attempt"
[ "$mode" != kuru ] || off "dry run, attempt $n recorded"
open_container || off "$CT_ERR"
has_vol "$CT_UBI" extroot || off "no extroot volume"
mkdir -p "$M"
mount -t ubifs -o noatime "ubi$CT_UBI:extroot" "$M" || off "mount failed"
if [ -d "$M/upper" ] && [ "$(cat "$M/extroot.id" 2>/dev/null)" = "$id" ]; then
	say "using ubi$CT_UBI:extroot (attempt $n, limit $max)"
	exit 0
fi
umount "$M"
off "volume was not prepared for this firmware"
__SON__
cat >common.sh <<'__SON__'
# ctroot: shared helpers. The caller sets K = directory of this kit (needed only by open_container).
BLOK_SHA=774680db8832d712fb24318e4fc9a5099864eb881b92579dc0e2e7de1a319174
say() { echo "ctroot: $*" >/dev/kmsg; }
sha() { [ -f "$1" ] && sha256sum <"$1" | cut -d' ' -f1; }
# power-cut safe one-line file write, read back
yaz() { echo "$2" >"$1.yeni" && mv "$1.yeni" "$1" && sync && [ "$(cat "$1")" = "$2" ]; }
bekle() { local i=0; while [ ! -e "$1" ] && [ $i -lt 10 ]; do sleep 1; i=$((i + 1)); done; [ -e "$1" ]; }
rom_id() {
	local r=/rom/etc/openwrt_release
	[ -f "$r" ] || r=/etc/openwrt_release
	cat /proc/version "$r" | sha256sum | cut -d' ' -f1
}
mtd_of() { sed -n "s/^mtd\([0-9][0-9]*\): .* \"$1\"\$/\1/p" /proc/mtd; }
ubi_of_mtd() {
	local d
	[ -n "$1" ] || return 1
	for d in /sys/class/ubi/ubi*; do
		[ -r "$d/mtd_num" ] && [ "$(cat "$d/mtd_num")" = "$1" ] && { echo "${d##*/ubi}"; return 0; }
	done
	return 1
}
has_vol() { [ -n "$1" ] && grep -qx "$2" /sys/class/ubi/ubi"$1"_*/name 2>/dev/null; }
# make "container" writable (RAM only, no flash write) and attach it; sets CT_UBI, or CT_ERR and returns 1
open_container() {
	local m s
	CT_UBI=""; CT_ERR=""
	m="$(mtd_of container)"; s="/sys/class/mtd/mtd$m"
	[ -n "$m" ] && [ "$(cat "$s/size") $(cat "$s/offset")" = "209715200 181403648" ] || { CT_ERR="no 200 MiB container partition at 0x0ad00000"; return 1; }
	[ "$(cat "$s/flags")" = 0x400 ] || insmod "$K/ctrw.ko"
	[ "$(cat "$s/flags")" = 0x400 ] || { CT_ERR="partition is not writable"; return 1; }
	CT_UBI="$(ubi_of_mtd "$m")" || { ubiattach -m "$m" >/dev/null 2>&1; CT_UBI="$(ubi_of_mtd "$m")"; } || { CT_ERR="attach failed"; return 1; }
	[ "$(cat "/sys/class/ubi/ubi$CT_UBI/ro_mode")" = 0 ] || { CT_ERR="UBI is read-only"; return 1; }
}
on_extroot() { grep -q '^ubi[0-9]*:extroot /overlay ubifs ' /proc/mounts; }
ic_katman() { grep -q '^/dev/ubi0_3 /overlay ubifs ' /proc/mounts; }
__SON__
cat >ctl <<'__SON__'
#!/bin/sh
# ctroot control, works on the extroot and on the internal overlay.
# ctl durum|kuru|dene|kalici|kapat|onayla|oto-onay
K=/lib/extroot; . $K/common.sh
I=/overlay; T=""
if on_extroot; then
	u="$(ubi_of_mtd "$(mtd_of ubi0)")" || { echo "HATA: ubi0 bagli degil"; exit 1; }
	I=/tmp/ctroot.i; T=1; mkdir -p $I
	mount -t ubifs -o noatime "ubi$u:rootfs_data" $I || { echo "HATA: ic katman baglanamadi"; exit 1; }
elif ! ic_katman; then
	echo "HATA: /overlay ne extroot ne ic katman"; exit 1
fi
rc=0; ayar="$(cat $I/extroot.on 2>/dev/null)"
case "$1" in
kuru) rm -f $I/extroot.try; yaz $I/extroot.on kuru || rc=1 ;;
dene) rm -f $I/extroot.try; yaz $I/extroot.on 1 || rc=1 ;;
kalici) rm -f $I/extroot.try; yaz $I/extroot.on 3 || rc=1 ;;
kapat) rm -f $I/extroot.on $I/extroot.try; [ ! -e $I/extroot.on ] || rc=1 ;;
onayla)	# by hand; refused when this boot fell back to the internal overlay
	if [ "$ayar" = kuru ] || on_extroot; then rm -f $I/extroot.try; echo "onaylandi"
	else echo "HATA: bu acilis ic katmanda, onaylanmadi"; rc=1; fi ;;
oto-onay) # used by the init script; only in permanent mode and only when the start got this far
	if [ "$ayar" = 3 ] && on_extroot && pidof netifd >/dev/null
	then rm -f $I/extroot.try; else rc=1; fi ;;
durum)
	on_extroot && echo "aktif: extroot" || echo "aktif: ic katman"
	echo "ayar: ${ayar:-kapali}  bitmemis acilis: $(cat $I/extroot.try 2>/dev/null || echo 0)"
	df -h /overlay | tail -n 1 ;;
*) echo "kullanim: ctl durum|kuru|dene|kalici|kapat|onayla"; rc=1 ;;
esac
sync
[ -z "$T" ] || umount $I
exit $rc
__SON__
cat >dogrula.sh <<'__SON__'
#!/bin/sh
# Check a boot that should be running on the extroot. Changes nothing. Last line must be "SONUC: 0 BAD".
# dogrula.sh internetsiz = the router had no internet before the installation either, do not ask for it
K=/lib/extroot; . $K/common.sh
bad=0; I=/tmp/ctroot.d
t() { if [ "$2" = "$3" ]; then echo "OK  $1"; else echo "BAD $1: got [$2] want [$3]"; bad=$((bad + 1)); fi; }
t extroot_active "$(on_extroot && echo y || echo n)" y
t size_over_60M "$([ "$(df -k /overlay | tail -n 1 | awk '{print $2}')" -gt 61440 ] && echo y || echo n)" y
t ubi_devices "$(cat /sys/class/ubi/ubi*/mtd_num | tr '\n' ' ')" "4 2 10 "
t calibration_mounted "$(grep -c ' /tmp/misc_ro ubifs ' /proc/mounts)" 1
t first_boot_scripts_done "$(for f in /rom/etc/uci-defaults/*; do [ -c "/overlay/upper/etc/uci-defaults/${f##*/}" ] || echo "${f##*/}"; done)" ""
t real_block "$(sha /sbin/block)" $BLOK_SHA
mkdir -p $I && mount -t ubifs -o noatime ubi0:rootfs_data $I
for f in network wireless dhcp firewall system dropbear; do t "settings_$f" "$(sha /etc/config/$f)" "$(sha $I/upper/etc/config/$f)"; done
t settings_readable "$([ -s $I/upper/etc/config/network ] && echo y || echo n)" y
umount $I
t lan_bridge "$([ -d /sys/class/net/br-lan ] && echo y || echo n)" y
t ssh_server "$(pidof dropbear >/dev/null && echo y || echo n)" y
if [ "$1" != internetsiz ]; then
# PPPoE and slow lines need a moment after the start: up to about 2 minutes
i=0; while [ $i -lt 24 ] && ! ping -c 1 -W 3 1.1.1.1 >/dev/null 2>&1; do sleep 5; i=$((i + 1)); done
t wan_up "$(ubus call network.interface.wan status 2>/dev/null | grep -c '"up": true')" 1
t internet "$(ping -c 2 -W 3 1.1.1.1 >/dev/null 2>&1 && echo y || echo n)" y
fi
echo "INFO $(dmesg | grep 'ctroot:' | tail -n 1)"
echo "INFO wifi: $(for d in /sys/class/net/phy*; do [ -e "$d" ] && echo "${d##*/}=$(cat $d/operstate)"; done | tr '\n' ' ')"
echo "INFO $(df -h /overlay | tail -n 1)"
echo "SONUC: $bad BAD"
__SON__
cat >durum.sh <<'__SON__'
#!/bin/sh
# READ ONLY. First line: HAL: acik | deneme | kapali | yarim | yok | yabanci
K="${0%/*}"; . "$K/common.sh"
if [ "$(cat /tmp/sysinfo/board_name)" != tplink,ex520v ]; then echo "HAL: yabanci"; echo "Bu cihaz EX520v degil: $(cat /tmp/sysinfo/board_name)"; exit 0; fi
if on_extroot; then case "$(/lib/extroot/ctl durum)" in *"ayar: 1 "*) echo "HAL: deneme" ;; *) echo "HAL: acik" ;; esac
elif ! ic_katman; then echo "HAL: yabanci"; echo "/overlay beklenen yerde degil"
elif grep -qs '^# ctroot:' /sbin/block && [ -x /lib/extroot/ctl ]; then echo "HAL: kapali"
elif [ -e /lib/extroot ] || [ -e /overlay/extroot.on ]; then echo "HAL: yarim"
else echo "HAL: yok"; fi
[ ! -x /lib/extroot/ctl ] || /lib/extroot/ctl durum
df -h /overlay | tail -n 1
dmesg | grep 'ctroot:' | tail -n 1
__SON__
cat >extroot-ok.init <<'__SON__'
#!/bin/sh /etc/rc.common
# ctroot: exists only in the extroot copy. Clears the unfinished-boot counter 30 seconds after a complete start.
START=99
start() {
	[ -x /lib/extroot/ctl ] || return 0
	( for i in 1 2 3 4 5 6; do sleep 30; /lib/extroot/ctl oto-onay && break; done ) </dev/null >/dev/null 2>&1 &
}
__SON__
cat >kaldir.sh <<'__SON__'
#!/bin/sh
# kaldir.sh HEPSINI-SIL = remove everything: wrapper, kit and the volume "extroot" WITH ITS CONTENT.
# Runs only on the internal overlay. Stock volumes that were deleted earlier do not come back.
K="${0%/*}"; . "$K/common.sh"
die() { echo "DUR: $*"; exit 1; }
[ "$1" = HEPSINI-SIL ] || die "kullanim: kaldir.sh HEPSINI-SIL"
[ "$(cat /tmp/sysinfo/board_name)" = tplink,ex520v ] || die "bu cihaz EX520v degil"
ic_katman || die "once yeni depoyu kapatip router'i yeniden baslat"
grep -q ' 6\.12\.108 ' /proc/version || die "cekirdek farkli, bu arac yalnizca v1.0.0 icindir"
rm -f /overlay/extroot.on /overlay/extroot.try; sync
# the real program must be back before its saved copy is deleted
# (after a factory reset neither of them exists, only the volume is left)
if [ -e /lib/extroot/block ] && [ "$(sha /sbin/block)" != $BLOK_SHA ]; then sh /lib/extroot/kur.sh kaldir || die "asil block programi geri konamadi"; fi
! grep -qs '^# ctroot:' /sbin/block || die "acilis betigi hala /sbin/block yerinde"
open_container || die "$CT_ERR"
if has_vol "$CT_UBI" extroot; then
	! grep -q "^ubi$CT_UBI:extroot " /proc/mounts || die "depo hala bagli; router'i yeniden baslatip tekrar dene"
	ubirmvol "/dev/ubi$CT_UBI" -N extroot || die "depo silinemedi"
fi
ubidetach -m "$(mtd_of container)" || die "container ayrilamadi"
[ ! -e /lib/extroot ] || rm -r /lib/extroot || die "dosyalar silinemedi"
sync; echo "TAMAM kaldir"
__SON__
cat >kontrol.sh <<'__SON__'
#!/bin/sh
# READ ONLY check of every assumption before anything is changed. Last line must be "SONUC: 0 BAD".
K="${0%/*}"; . "$K/common.sh"
bad=0
t() { if [ "$2" = "$3" ]; then echo "OK  $1"; else echo "BAD $1: got [$2] want [$3]"; bad=$((bad + 1)); fi; }
has() { command -v "$1" >/dev/null && echo y || echo n; }
m="$(mtd_of container)"; s=/sys/class/mtd/mtd$m
t board "$(cat /tmp/sysinfo/board_name)" tplink,ex520v
t kernel "$(uname -r)" 6.12.108
t cmdline "$(grep -o 'ubi.mtd=[^ ]*' /proc/cmdline | tr '\n' ' ')" "ubi.mtd=ubi0 "
t kernel_volume "$(cat /sys/class/ubi/ubi0_1/name)" kernel
t kernel_sha "$(head -c 4500504 /dev/ubi0_1 | sha256sum | cut -d' ' -f1)" 1b7fc684071d6dd69553fc8e6f97c4c5a6cc1bd803c2cf7da42ae4cb82a76754
t module_reference "$(sha /lib/modules/6.12.108/nf_flow_table_inet.ko)" 89ff10b77dead92e8e3a9353063ddf9394c82bc0fb184a166c035fa842ea896a
t symbols "$(grep -cE ' T (get_mtd_device_nm|put_mtd_device)$' /proc/kallsyms)" 2
t modules_enabled "$(cat /proc/sys/kernel/modules_disabled)" 0
t real_block "$(sha /sbin/block)" $BLOK_SHA
[ -e /sbin/block ] || echo "INFO PAKET-YOK block-mount"
t block_not_in_rom "$([ -e /rom/sbin/block ] && echo y || echo n)" n
t overlay "$(ic_katman && echo y || echo n)" y
t overlay_volume "$(cat /sys/class/ubi/ubi0_3/name)" rootfs_data
t overlay_free_2M "$([ "$(df -k /overlay | tail -n 1 | awk '{print $4}')" -gt 2048 ] && echo y)" y
t container_number "$m" 10
t container_size "$(cat $s/size)" 209715200
t container_offset "$(cat $s/offset)" 181403648
t container_erasesize "$(cat $s/erasesize)" 262144
t container_flags "$(cat $s/flags)" 0x0
t container_bad_blocks "$(cat $s/bad_blocks)" 0
t ubi_devices "$(cat /sys/class/ubi/ubi*/mtd_num | tr '\n' ' ')" "4 2 "
t failsafe_button_module "$(grep -c '^gpio_button_hotplug ' /proc/modules)" 1
t stock_flag_unset "$(fw_printenv -n tp_boot_idx 2>/dev/null)" ""
t trial_flag_unset "$(fw_printenv -n ex520v_trial 2>/dev/null)" ""
t fstab_no_overlay "$(uci -q show fstab | grep -c "target='/overlay'")" 0
t lan_bridge "$([ -d /sys/class/net/br-lan ] && echo y || echo n)" y
t ssh_server "$(pidof dropbear >/dev/null && echo y || echo n)" y
t not_installed_yet "$([ -e /lib/extroot ] || [ -e /overlay/extroot.on ] && echo y || echo n)" n
t first_boot_scripts_done "$(for f in /rom/etc/uci-defaults/*; do [ -c "/overlay/upper/etc/uci-defaults/${f##*/}" ] || echo "${f##*/}"; done)" ""
for c in ubiattach ubidetach ubimkvol ubirmvol insmod tar cmp sync find awk sort wc dd tail pidof sha256sum; do t "tool_$c" "$(has $c)" y; done
echo "INFO panic=$(cat /proc/sys/kernel/panic) panic_on_oops=$(cat /proc/sys/kernel/panic_on_oops) lan1=$(cat /sys/class/net/lan1/carrier 2>/dev/null) lan2=$(cat /sys/class/net/lan2/carrier 2>/dev/null) lan3=$(cat /sys/class/net/lan3/carrier 2>/dev/null)"
echo "INFO wan_up=$(ubus call network.interface.wan status 2>/dev/null | grep -c '"up": true') internet=$(ping -c 2 -W 3 1.1.1.1 >/dev/null 2>&1 && echo y || echo n)"
echo "INFO preinit used block: $(dmesg | grep -c 'loading kmods from internal overlay')"
echo "SONUC: $bad BAD"
__SON__
cat >kopyala.sh <<'__SON__'
#!/bin/sh
# Copies the internal overlay into the volume "extroot", proves the copy from flash, then marks it usable.
# Writes only inside that volume. An existing copy is replaced only with: kopyala.sh --uzerine-yaz
K=/lib/extroot; . $K/common.sh
M=/tmp/ctroot.x; W=/tmp/ctroot.w
die() { echo "DUR: $*"; umount $M 2>/dev/null; exit 1; }
bagla() {
	mkdir -p $M; ! grep -q " $M " /proc/mounts || die "$M zaten bagliydi, tekrar dene"
	mount -t ubifs -o noatime "ubi$CT_UBI:extroot" $M || die "baglanamadi"
	grep -q "^ubi$CT_UBI:extroot $M ubifs " /proc/mounts || die "yanlis birim bagli"
}
ic_katman || die "ic katmanda calismiyor (once: ctl kapat, sonra reboot)"
[ ! -e /overlay/extroot.on ] || die "extroot acik; once ctl kapat"
[ "$(rom_id)" = "$(cat $K/rom-id)" ] || die "rom-id uyusmuyor"
[ "$(sha $K/block)" = $BLOK_SHA ] || die "$K/block gercek program degil"
open_container || die "$CT_ERR"
has_vol "$CT_UBI" extroot || die "extroot birimi yok"
bagla
[ ! -e $M/extroot.id ] || [ "$1" = --uzerine-yaz ] || die "birimde hazir bir kopya var; icindeki paket ve ayarlar silinir. Bilerek yapiyorsan: kopyala.sh --uzerine-yaz"
rm -rf "${M:?}/extroot.id" "${M:?}/upper" "${M:?}/work" || die "eski icerik silinemedi"
sync
tar -C /overlay -cf - upper | tar -C $M -xf - || die "kopya"
cp -p $K/block $M/upper/sbin/block || die "block"
mkdir -p $M/work
# unmount and mount again so that the comparison reads the flash, not the page cache
sync; umount $M || die "umount"; bagla
# Not compared: the overlayfs attribute "opaque". A ROM directory that was deleted and created again shows its ROM files again.
meta() { ( cd "$1" && find . ! -path ./sbin/block -exec ls -ldn {} \; ) | awk '{ if ($1 ~ /^[bc]/) { s = $5 $6; i = 7 } else { s = $5; i = 6 }
	if ($1 ~ /^d/) s = "-"; n = ""; for (k = i + 3; k <= NF; k++) n = n " " $k; print $1, $3, $4, s n }' | sort; }
sums() { ( cd "$1" && find . -type f ! -path ./sbin/block -exec sha256sum {} \; ) | sort -k 2; }
mkdir -p $W
meta /overlay/upper >$W/m1; meta $M/upper >$W/m2
sums /overlay/upper >$W/s1; sums $M/upper >$W/s2
a=$(wc -l <$W/m1); b=$(wc -l <$W/s1)
echo "girdi: $a  dosya: $b  silinmis-isareti: $(grep -c '^c' $W/m1)"
[ "$a" -ge 60 ] && [ "$b" -ge 30 ] || die "liste cok kisa, karsilastirma guvenilmez"
cmp $W/m1 $W/m2 || die "izin/sahip/tur farki"
cmp $W/s1 $W/s2 || die "icerik farki"
[ "$(sha $M/upper/sbin/block)" = $BLOK_SHA ] || die "block farki"
# every first-boot script of the ROM must be marked as done, or Wi-Fi and WAN settings would be reset
n=0
for f in /rom/etc/uci-defaults/*; do
	[ -c "$M/upper/etc/uci-defaults/${f##*/}" ] || die "ilk acilis betigi isaretsiz: ${f##*/}"
	n=$((n + 1))
done
[ $n -ge 20 ] || die "ilk acilis betikleri bulunamadi ($n)"
mkdir -p $M/upper/etc/init.d $M/upper/etc/rc.d
cp $K/extroot-ok.init $M/upper/etc/init.d/extroot-ok && chmod 755 $M/upper/etc/init.d/extroot-ok || die "init"
ln -sf ../init.d/extroot-ok $M/upper/etc/rc.d/S99extroot-ok || die "rc.d"
sync; cp $K/rom-id $M/extroot.id && cmp $K/rom-id $M/extroot.id || die "isaret"
sync; umount $M || die "umount"
echo "TAMAM kopya ($n ilk acilis betigi isaretli, extroot henuz kapali)"
__SON__
cat >kur.sh <<'__SON__'
#!/bin/sh
# kur.sh hazirlik = save the real block program and the firmware id (boot unchanged)
# kur.sh sarmala  = put the wrapper at /sbin/block (extroot stays off)
# kur.sh kaldir   = put the real block program back
K=/lib/extroot; . $K/common.sh
die() { echo "DUR: $*"; exit 1; }
geri() { cp -p $K/block /sbin/block.yeni && [ "$(sha /sbin/block.yeni)" = $BLOK_SHA ] && sync && mv /sbin/block.yeni /sbin/block && sync; }
ic_katman || die "ic katmanda calismiyor (once: ctl kapat, sonra reboot)"
if [ "$1" != hazirlik ]; then [ "$(sha $K/block)" = $BLOK_SHA ] || die "$K/block gercek program degil; once hazirlik"; fi
case "$1" in
hazirlik)
	# never overwrite a good saved copy, never save anything but the known program
	if [ "$(sha $K/block)" != $BLOK_SHA ]; then
		[ "$(sha /sbin/block)" = $BLOK_SHA ] || die "/sbin/block beklenen program degil"
		cp -p /sbin/block $K/block.yeni && [ "$(sha $K/block.yeni)" = $BLOK_SHA ] || die "block kopyasi bozuk"
		mv $K/block.yeni $K/block
	fi
	yaz $K/rom-id "$(rom_id)" || die "rom-id yazilamadi"
	[ "$(wc -c <$K/rom-id)" -eq 65 ] || die "rom-id bozuk"
	$K/block info | grep -q 'TYPE="ubifs"' || die "kaydedilen block calismiyor"
	echo "TAMAM hazirlik" ;;
sarmala)
	[ "$(rom_id)" = "$(cat $K/rom-id)" ] || die "rom-id uyusmuyor"
	[ ! -e /overlay/extroot.on ] || die "extroot acik; once ctl kapat"
	rm -f /overlay/extroot.try
	$K/block info >/tmp/ctroot.b1
	cp $K/block-wrapper.sh /sbin/block.yeni && chmod 755 /sbin/block.yeni && cmp $K/block-wrapper.sh /sbin/block.yeni || die "sarmalayici kopyalanamadi"
	sync; mv /sbin/block.yeni /sbin/block; sync
	/sbin/block info >/tmp/ctroot.b2
	if ! grep -q 'TYPE="ubifs"' /tmp/ctroot.b2 || ! cmp /tmp/ctroot.b1 /tmp/ctroot.b2; then geri; die "sarmalayici ile block farkli davrandi, geri alindi"; fi
	echo "TAMAM sarmala (extroot kapali)" ;;
kaldir) geri || die "geri konamadi"; echo "TAMAM kaldir" ;;
*) die "kullanim: kur.sh hazirlik|sarmala|kaldir" ;;
esac
__SON__
cat >kurulum.sh <<'__SON__'
#!/bin/sh
# kurulum.sh yan <sha256 of container>                       (stock volumes stay, about 82 MB)
# kurulum.sh tam <sha256 of container> STOK-VERISI-SILINSIN  (stock volumes deleted, about 166 MB)
# Creates and tests the volume, copies the system, installs the wrapper in dry-run mode. Does not reboot.
K="${0%/*}"; . "$K/common.sh"
die() { echo "DUR: $*"; exit 1; }
case "$1:$3" in yan:|tam:STOK-VERISI-SILINSIN) ;; *) die "kullanim: kurulum.sh yan|tam <ozet> [onay]" ;; esac
sh "$K/kontrol.sh" >/tmp/ctroot.k; [ "$(tail -n 1 /tmp/ctroot.k)" = "SONUC: 0 BAD" ] || { grep '^BAD' /tmp/ctroot.k; die "on kontrol gecmedi, hicbir sey yazilmadi"; }
# the backup on the PC must be a backup of THIS router in THIS state
[ ${#2} = 64 ] && [ "$(sha256sum <"/dev/mtd$(mtd_of container)ro" | cut -d' ' -f1)" = "$2" ] || die "bilgisayardaki yedek bu router'in su anki haline ait degil, hicbir sey yazilmadi"
# from here on the router counts as "yarim" until everything is done
mkdir -p /lib/extroot && cp "$K"/* /lib/extroot/ && sync || die "dosyalar kopyalanamadi"
for f in "$K"/*; do cmp "$f" "/lib/extroot/${f##*/}" || die "${f##*/} bozuk kopyalandi"; done
K=/lib/extroot
insmod $K/ctrw.ko || die "modul yuklenemedi"
for d in /sys/class/mtd/mtd*; do
	case "$d" in *ro) continue ;; esac
	case "$(cat $d/name):$(cat $d/flags)" in container:0x400|ubi0:0x400|u-boot-env:0x400|*:0x0) ;; *) die "beklenmeyen yazma izni: $(cat $d/name)" ;; esac
done
sh $K/birim.sh "$1" ${3:+"$3"} | tee /tmp/ctroot.b; case "$(tail -n 1 /tmp/ctroot.b)" in "TAMAM birim"*) ;; *) die "depo olusturulamadi" ;; esac
sh $K/kur.sh hazirlik && sh $K/kopyala.sh && sh $K/kur.sh sarmala && $K/ctl kuru || die "kurulum yarim kaldi"
echo "TAMAM kurulum"
__SON__
cat >yedek.sh <<'__SON__'
#!/bin/sh
# READ ONLY. yedek.sh liste = name, size and sha256 of every partition except the running system (ubi0)
#            yedek.sh akis  = the same partitions as one raw stream;  yedek.sh ayar = OpenWrt settings (.tar.gz)
#            yedek.sh ozet  = sha256 of the container partition
K="${0%/*}"; . "$K/common.sh"
P="0 1 2 3 5 6 7 8 9"
# once container is in use it changes all the time, a raw copy would be worthless
[ -n "$(ubi_of_mtd "$(mtd_of container)")" ] || P="$P $(mtd_of container)"
ozet() { sha256sum <"/dev/mtd${1}ro" | cut -d' ' -f1; }
case "$1" in
liste) for i in $P; do echo "PARCA mtd$i $(cat /sys/class/mtd/mtd$i/name) $(cat /sys/class/mtd/mtd$i/size) $(ozet $i)"; done; echo "TAMAM liste" ;;
akis) for i in $P; do cat "/dev/mtd${i}ro" || exit 1; done ;;
ayar) exec sysupgrade -b - ;;
ozet) echo "OZET $(ozet "$(mtd_of container)")" ;;
*) echo "kullanim: yedek.sh liste|akis|ayar|ozet"; exit 1 ;;
esac
__SON__
# ctrw.ko: 2584 baytlik cekirdek modulu, sekizlik yazimla. Kaynagi: kaynak/modul/ctrw.S
{
printf '\177\105\114\106\002\001\001\000\000\000\000\000\000\000\000\000\001\000\267\000\001\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\130\006\000\000\000\000\000\000\000\000\000\000\100\000\000\000\000\000\100\000\017\000\016\000'
printf '\300\003\137\326\375\173\276\251\375\003\000\221\363\013\000\371\000\000\000\220\000\000\000\221\000\000\000\224\037\004\100\261'
printf '\010\002\000\124\363\003\000\252\240\002\200\022\141\006\100\371\002\220\241\322\077\000\002\353\301\000\000\124\141\006\100\271'
printf '\201\000\000\065\001\200\200\122\141\006\000\271\000\000\200\122\340\033\000\271\340\003\023\252\000\000\000\224\340\033\100\271'
printf '\363\013\100\371\375\173\302\250\300\003\137\326\000\000\000\000\014\000\000\000\000\000\000\000\023\001\000\000\001\000\000\000'
printf '\000\000\000\000\000\000\000\000\020\000\000\000\000\000\000\000\025\001\000\000\001\000\000\000\000\000\000\000\000\000\000\000'
printf '\024\000\000\000\000\000\000\000\033\001\000\000\005\000\000\000\000\000\000\000\000\000\000\000\124\000\000\000\000\000\000\000'
printf '\033\001\000\000\006\000\000\000\000\000\000\000\000\000\000\000\143\157\156\164\141\151\156\145\162\000\154\151\143\145\156\163'
printf '\145\075\107\120\114\000\144\145\163\143\162\151\160\164\151\157\156\075\105\130\065\062\060\166\072\040\155\141\153\145\040\164'
printf '\150\145\040\163\164\157\143\153\040\143\157\156\164\141\151\156\145\162\040\115\124\104\040\160\141\162\164\151\164\151\157\156'
printf '\040\167\162\151\164\141\142\154\145\000\144\145\160\145\156\144\163\075\000\156\141\155\145\075\143\164\162\167\000\166\145\162'
printf '\155\141\147\151\143\075\066\056\061\062\056\061\060\070\040\123\115\120\040\155\157\144\137\165\156\154\157\141\144\040\141\141'
printf '\162\143\150\066\064\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\143\164\162\167\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\070\001\000\000\000\000\000\000\001\001\000\000\003\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\003\000\004\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\001\000\000\000\000\000\002\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\004\000\000\000\022\000\002\000\000\000\000\000\000\000\000\000\150\000\000\000\000\000\000\000'
printf '\020\000\000\000\021\000\006\000\000\000\000\000\000\000\000\000\300\002\000\000\000\000\000\000\036\000\000\000\020\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\060\000\000\000\020\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\044\170\000\151\156\151\164\137\155\157\144\165\154\145\000\137\137\164\150\151\163\137\155'
printf '\157\144\165\154\145\000\147\145\164\137\155\164\144\137\144\145\166\151\143\145\137\156\155\000\160\165\164\137\155\164\144\137'
printf '\144\145\166\151\143\145\000\000\056\164\145\170\164\000\056\151\156\151\164\056\164\145\170\164\000\056\162\145\154\141\056\151'
printf '\156\151\164\056\164\145\170\164\000\056\162\157\144\141\164\141\056\163\164\162\061\056\070\000\056\155\157\144\151\156\146\157'
printf '\000\056\147\156\165\056\154\151\156\153\157\156\143\145\056\164\150\151\163\137\155\157\144\165\154\145\000\056\162\145\154\141'
printf '\056\147\156\165\056\154\151\156\153\157\156\143\145\056\164\150\151\163\137\155\157\144\165\154\145\000\056\160\154\164\000\056'
printf '\151\156\151\164\056\160\154\164\000\056\164\145\170\164\056\146\164\162\141\143\145\137\164\162\141\155\160\157\154\151\156\145'
printf '\000\056\151\156\151\164\056\164\145\170\164\056\146\164\162\141\143\145\137\164\162\141\155\160\157\154\151\156\145\000\056\163'
printf '\171\155\164\141\142\000\056\163\164\162\164\141\142\000\056\163\150\163\164\162\164\141\142\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\001\000\000\000\001\000\000\000'
printf '\006\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\100\000\000\000\000\000\000\000\004\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\004\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\007\000\000\000\001\000\000\000'
printf '\006\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\104\000\000\000\000\000\000\000\150\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\004\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\022\000\000\000\004\000\000\000'
printf '\100\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\260\000\000\000\000\000\000\000\140\000\000\000\000\000\000\000'
printf '\014\000\000\000\002\000\000\000\010\000\000\000\000\000\000\000\030\000\000\000\000\000\000\000\042\000\000\000\001\000\000\000'
printf '\062\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\020\001\000\000\000\000\000\000\012\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\010\000\000\000\000\000\000\000\001\000\000\000\000\000\000\000\061\000\000\000\001\000\000\000'
printf '\002\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\032\001\000\000\000\000\000\000\214\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\001\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\072\000\000\000\001\000\000\000'
printf '\003\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\300\001\000\000\000\000\000\000\300\002\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\100\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\124\000\000\000\004\000\000\000'
printf '\100\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\200\004\000\000\000\000\000\000\030\000\000\000\000\000\000\000'
printf '\014\000\000\000\006\000\000\000\010\000\000\000\000\000\000\000\030\000\000\000\000\000\000\000\163\000\000\000\001\000\000\000'
printf '\006\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\230\004\000\000\000\000\000\000\001\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\001\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\170\000\000\000\001\000\000\000'
printf '\002\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\231\004\000\000\000\000\000\000\001\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\001\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\202\000\000\000\001\000\000\000'
printf '\006\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\232\004\000\000\000\000\000\000\001\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\001\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\232\000\000\000\001\000\000\000'
printf '\002\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\233\004\000\000\000\000\000\000\001\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\001\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\267\000\000\000\002\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\240\004\000\000\000\000\000\000\250\000\000\000\000\000\000\000'
printf '\015\000\000\000\003\000\000\000\010\000\000\000\000\000\000\000\030\000\000\000\000\000\000\000\277\000\000\000\003\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\110\005\000\000\000\000\000\000\077\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\001\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\307\000\000\000\003\000\000\000'
printf '\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\207\005\000\000\000\000\000\000\321\000\000\000\000\000\000\000'
printf '\000\000\000\000\000\000\000\000\001\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000'
} >ctrw.ko
sha256sum -c >/tmp/ex520v-kit.log 2>&1 <<'__SON__' || { echo 'DUR: dosyalar router tarafina bozuk ulasti'; exit 1; }
a563b7283a18b9ff3d401a61a63e723c32eb3f805d6a82ad6859ec765fb16fff  asama.sh
84f4bd0d4994ad0895cdb64a53c1234adb0c3100583ace8111e92f944374d4fd  birim.sh
c53c68f3afd919c207049751299e83b35423ce5599d9967d7694abf45a813e19  block-wrapper.sh
ece5b71b624ef12a8c72aa22d2f874c4f4975df68c3d4bd32af3f6c6512b7eb6  common.sh
b0d7db26636223b5ea146be80f50a3223e115b49780d6b6343651c992614f647  ctl
13859dd8efa605867fb611c3068028d54ee4155b7ca1d5c715e2960c93b462cd  dogrula.sh
7bb6a48a35d5e357b91d714f8d76f9fe370109383317d6f7b03fe4753f6f9aae  durum.sh
929ec51c927302c2209385c87e22a7b930c89a965bb35d5f2c2316460c44f933  extroot-ok.init
f01f81e9e88cd1c6c88c3b88ed58d145332fabce5f88eb15837f4c3e2634c6ff  kaldir.sh
ff214066c11b6a542e75f47d97faab9a62e4c21be02c904aa5efa9a86a7fa27d  kontrol.sh
23fa70b99b1607bea6b8fa8aa5cc47a985b1e5b02ee30135a3fd8535a3de3fe2  kopyala.sh
b3e3702758f58b9f027392f567bccfdb65e8310754e4d9c2606fee2ca2563273  kur.sh
0ec6b187d78828dde3d6b0c04a4a09dd50bf9ded84c7c72bb8202cf8dc8be6a2  kurulum.sh
1b3259d0d86f6574d7c9a13232662d7130e418f3c35d16336bfe9f74b8f5de7c  yedek.sh
581dd4f520e12af014a35997be858e916be3d6e8a17b92c7c1d60f7150b713ad  ctrw.ko
__SON__
chmod 755 *.sh ctl; cd /
