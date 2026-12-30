# ---- Bilgisayar tarafi (PowerShell). Router tarafi asagida #ROUTER-BASLA satirindan sonra. ----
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
