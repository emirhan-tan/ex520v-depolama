# EX520v Depolama

TP-Link EX520v'ye kurulu OpenWrt'nin **13 MB**'lık depolama alanını **82 MB** ya da **166 MB** yapar.
Bunun için router'ın kendi içindeki, OpenWrt'nin kullanmadığı 200 MB'lık bölümü kullanır. USB bellek gerekmez.

Tek dosya: [`EX520v-Depolama.bat`](EX520v-Depolama.bat). Windows 10 / 11'de çift tıklanır, menüden ilerlenir.

> **English:** Extends the OpenWrt overlay of a TP-Link EX520v from 13 MB to 82 or 166 MB using the unused internal
> `container` partition. Bootloader and kernel are never written. Works only with
> [yibudak/ex520v-openwrt](https://github.com/yibudak/ex520v-openwrt) v1.0.0.
> Experimental, no warranty: the method was used on one real device; this .bat has completed an installation only against
> a simulated router. The 166 MB option permanently deletes stock TP-Link data. Program and documentation are in Turkish.

## Önce bunu oku

- **Yalnızca** TP-Link EX520v + [yibudak/ex520v-openwrt](https://github.com/yibudak/ex520v-openwrt) **v1.0.0** içindir.
  Çekirdek, bölümler ya da araçlar farklıysa hiçbir şey yazmadan durur. TP-Link bölümünün **içi** beklenenden farklıysa bunu
  ancak kurulumun başında görür: hiçbir veriyi silmeden durur, durum "yarım" görünür, menü 7 ile temizlenir.
- Yöntem **tek bir gerçek cihazda** denendi. Bu `.bat` ise baştan sona yalnızca sahte router'a karşı sınandı
  (ayrıntı: [Ne denendi, ne denenmedi](#ne-denendi-ne-denenmedi)).
- **Garanti yok, sorumluluk sende** ([Sorumluluk reddi](#sorumluluk-reddi)). Router'ın başında ol, işlem sırasında fişi çekme.
- TP-Link ve OpenWrt ile bir bağı yoktur.

## Kullanım

1. **Önce şifrelerini koy:** LuCI > Sistem > Yönetim'den root şifresi, Kablosuz'dan Wi-Fi şifresi. Router eski depolamaya
   dönerse **kurulum günündeki şifreler geri gelir**, sonradan koyduğun şifre orada yoktur.
2. [`KURTARMA.txt`](KURTARMA.txt) dosyasını telefonuna kopyala.
3. Bilgisayarı kabloyla router'ın **LAN1** yuvasına bağla.
4. `EX520v-Depolama.bat` dosyasını indir. İstersen önce Not Defteri ile aç: düz metindir, yalnızca 2,5 KB'lık `ctrw.ko`
   sayı dizisi olarak gömülüdür. Dosya imzalı olmadığı için Windows "bilinmeyen yayımcı" uyarısı verebilir. Windows 11'de
   Akıllı Uygulama Denetimi açıksa internetten inen `.bat` dosyalarını tamamen engelleyebilir; o durumda başka bilgisayar kullan.
5. Çift tıkla, router'ın adresini yaz ve menüden sırayla git:

| Menü | Ne yapar | Router'a yazar mı |
|---|---|---|
| **1** Uygun mu | Model, yazılım, bölümler ve araçlar için 40'tan fazla kontrol. `block-mount` paketi eksikse kurmayı önerir | Yalnızca o paketi onaylarsan |
| **2** Yedek al | OpenWrt'nin çalıştığı bölüm (ubi0) dışındaki flaş bölümlerini (yaklaşık 345 MB) ve ayarları bilgisayara indirir, tek tek karşılaştırır. Ham bölümleri geri yazan bir menü yoktur | Hayır |
| **3** Kurtarma provası | Ters bir durumda içeri girebildiğini sen sağlamken gösterir | Hayır, yalnızca yeniden başlatır |
| **4** Kur | Depoyu açar, sınar, sistemi kopyalar, 4 kez yeniden başlatır | Evet |

Kurulum, `container` bölümünün o anki haline ait doğrulanmış bir yedek yoksa başlamaz. Yarıda koparsa menü 4 kaldığı yerden
devam eder ya da menü 7 ile temizlemeni ister.

`block-mount` v1.0.0'ın içinde gelmez, OpenWrt'nin paket deposundan kurulur. Araç yalnızca denenen sürümünü
(`2026.05.23~16718b6e-r1`) tanır; depoda sürüm değişirse kurulumu reddeder.

Kurulumdan sonra router'ın fişini bir kez çekip tak ve depolamanın yerinde olduğuna menü 5 ile bak.

Yedekler `C:\Users\<adın>\EX520v-yedek` klasöründedir. İçinde **Wi-Fi şifren ve cihazına özel bilgiler** var:
silme, kimseyle paylaşma, GitHub'a yükleme.

### 82 mi, 166 mı?

| | 82 MB (önerilen) | 166 MB |
|---|---|---|
| TP-Link verisi | Yerinde kalır | `app_Wifispot` ve `cfg_Wifispot` **kalıcı silinir** |
| OpenWrt'ye etkisi | Yok | Yok |
| Orijinal yazılıma dönersen | Beklenen: değişen bir şey yok (denenmedi) | Root erişimi kaybolabilir, tekrar OpenWrt'ye geçmek için seri kablo gerekebilir |

Silinen verinin ham yedeği bilgisayarında kalır ama geri yüklemesi **denenmedi**.

## Nasıl çalışıyor

1. 200 MB'lık `container` bölümü çekirdekte salt okunur işaretli. 2,5 KB'lık `ctrw.ko` modülü bu işareti yalnızca **RAM'de**
   kaldırır. Yeniden başlatınca etkisi kalmaz.
2. Bölümde `extroot` adlı bir depo açılır, 32 MB yazılıp geri okunarak sınanır, sistem oraya kopyalanıp dosya dosya
   karşılaştırılır.
3. Açılışta OpenWrt'nin zaten çağırdığı `/sbin/block` programının önüne küçük bir betik konur. Betik modülü yükler, depoyu
   bağlar. Depo açılamazsa OpenWrt eski depolamayla açılır. Depo açılıyor ama içindeki
   ayarlar bozuksa kendiliğinden dönmez: `KURTARMA.txt` 1. ya da 2. adım.
4. Betik riskli bir şey yapmadan önce denemeyi flaşa yazar. **Deneme sırasında 1, kurulumdan sonra 3 yarım açılışın
   ardından router eski depolamaya kendisi döner.**

Önyükleyiciye, U-Boot ayarlarına, çekirdeğe, kök dosya sistemine ve orijinal yazılımın bölümüne **yazılmaz**.

## Bilmen gerekenler

- **OpenWrt'yi güncellersen (`sysupgrade`)** router küçük depolamaya döner ve bu araç yeni sürümde çalışmaz. Güncellemeden
  önce menü 7 ile kaldır. Araç yeni sürüme uyarlanana kadar bekle.
- **Router eski depolamaya düşerse** kurulum günündeki ayarlarla açılır. Verilerin durur, menü 6 ile yeniden açılır.
  Elektrik üst üste üç kez açılışın ortasında kesilirse de böyle olur.
- **Kaldırma (menü 7)** depoyu içindeki paket ve ayarlarla siler. Önce menü 2 ile ayar yedeği al.
- `kmod-...` paketleri yine kurulmaz. Sebebi yer değil, depodaki paketlerin bu çekirdekle uyuşmaması.
- **RESET'e uzun basma**, o fabrika ayarına döndürür. Fabrika ayarı yeni depoyu **silmez**: içindeki ayarlar ve şifreler
  router'da kalır. Router'ı başkasına vermeden önce menü 7'yi çalıştır.

## Ne denendi, ne denenmedi

| | Durum |
|---|---|
| Yöntem ve router betikleri, 166 MB seçeneği | Bir gerçek cihazda kuruldu: yeniden başlatma, geri dönüş koruması, paket kurma |
| Kurtarma provası (menü 3) | Aynı cihazda yapıldı, bu dosyadakinin bir önceki haliyle |
| Acil kurtarma (menü 8) | **Denenmedi**; yalnızca aynı yoldan içeri girilebildiği provayla görüldü |
| Üç yarım açılıştan sonra geri dönüş | Yalnızca sahte router'da; gerçek cihazda bir yarım açılışla denendi |
| `.bat`: bağlanma, durum, yedek alma (`container` hariç) | Gerçek cihazda çalıştı |
| `.bat`: uygunluk kontrolü, `block-mount` kurma, kurulum, kapatma, kaldırma | Yalnızca sahte router'da (kontrol ve kurulum betikleri gerçek cihazda elle çalıştırıldı) |
| 82 MB seçeneği | Yalnızca sahte router'da |
| Elektrik kesintisi, uzun süreli kullanım, başka cihaz | **Denenmedi** |
| Silinen TP-Link verisini geri yükleme | **Denenmedi** |

## Kaynaktan üretme ve kontrol

`.bat` elle yazılmaz, `kaynak/` klasöründen üretilir:

```
python kaynak/derle.py --kontrol      .bat kaynakla birebir mi
python kaynak/derle.py                yeniden üret
dash   test/benzet.sh   <yeni klasör>  router betikleri, sahte router (Git Bash)
python test/bat_dene.py <yeni klasör>  .bat baştan sona, sahte router (Windows + Git Bash)
```

`ctrw.ko`'nun kaynağı [`kaynak/modul/ctrw.S`](kaynak/modul/ctrw.S), C karşılığı dosyanın başındadır. Aynı dosyayı kendin
üretmek için router'dan `/lib/modules/6.12.108/libcrc32c.ko` dosyasını al:

```
python kaynak/modul/ko_yap.py yeni.ko libcrc32c.ko
sha256sum yeni.ko kaynak/modul/ctrw.ko
```

`ko_yap.py` makine kodunu hazır taşır, `ctrw.S`'yi okumaz. Kodun kaynağa uyduğunu görmek için iki çıktıyı karşılaştır:

```
aarch64-linux-gnu-as kaynak/modul/ctrw.S -o ctrw.o
aarch64-linux-gnu-objdump -dr -j .init.text ctrw.o
aarch64-linux-gnu-objdump -dr -j .init.text kaynak/modul/ctrw.ko
```

## Sorumluluk reddi

- Bu araç deneyseldir ve hiçbir garanti verilmeden, "olduğu gibi" sunulur.
- Router'ın açılmaz hale gelebilir; ayarların, paketlerin ve TP-Link verisi silinebilir. En kötü durumda kurtarmak için
  kasayı açıp seri kablo (UART) bağlamak gerekebilir.
- Cihazın garanti dışı kalabilir. Cihaz internet sağlayıcına aitse önce sözleşmene bak.
- Aracı kullanmak kendi kararın ve kendi sorumluluğundur. Cihaz arızası, veri kaybı, internet kesintisi ya da başka bir
  zarardan, yasanın izin verdiği ölçüde sorumluluk kabul edilmez.
- Ne yaptığından emin değilsen kurma. Kuracaksan önce bu sayfanın tamamını oku ve menü 2 ile yedek al.
- OpenWrt'yi EX520v'ye taşıyan yibudak bu aracı geliştirmedi. Bu araçla ilgili sorunları ona değil,
  [buraya](https://github.com/emirhan-tan/ex520v-depolama/issues) yaz.
- TP-Link, Türk Telekom ve OpenWrt ile hiçbir bağı yoktur. Marka adları sahiplerine aittir.

> **English:** Provided "as is", without warranty of any kind. It may brick your router, delete data or void your warranty.
> You use it at your own risk; to the extent permitted by law, no liability is accepted for any damage.

## Lisans ve teşekkür

GPL-2.0-or-later ([LICENSE](LICENSE)). OpenWrt'yi EX520v'ye taşıyan
[yibudak/ex520v-openwrt](https://github.com/yibudak/ex520v-openwrt) projesine teşekkürler.
Bu depoda TP-Link'e ait hiçbir dosya yoktur.
