# Total War: Shogun 1 Gold Türkçe Yama (Tam Türkçe Karakter Destekli)

**Shogun: Total War 1** (**Total War: Shogun 1 Gold Edition** — ana oyun + **The Mongol Invasion** eklentisi) için **tam Türkçe karakter destekli (`Ç ç Ğ ğ İ ı Ö ö Ş ş Ü ü`)**, **ek program gerektirmeyen**, tek tıkla kurulabilen ve telif haklarına uygun açık kaynaklı **Türkçe yama** aracı.

> **Shogun 1 Türkçe yama indir:** Sağ üstteki yeşil **`Code → Download ZIP`** butonuna tıklayıp klasöre çıkartın ve **`Turkce_Yamayi_Kur.bat`** dosyasına çift tıklayın. Node.js, Python veya internet bağlantısı gerekmez!

![Total War: Shogun 1 Gold Türkçe Yama Ana Menü Ekran Görüntüsü](docs/screenshots/ana-menu.jpg)

## Oyun İçi Ekran Görüntüleri

| Sefer Seçimi ve Başlangıç Konumları | Klan Seçimi ve Birlik Listesi |
| :---: | :---: |
| ![Shogun Total War 1 Türkçe Yama Sefer Seçimi](docs/screenshots/sefer-secimi.jpg) | ![Shogun Total War 1 Türkçe Yama Klan Seçimi](docs/screenshots/klan-secimi.jpg) |
| **Sefer Haritası ve Arayüz** | **Ayarlar Menüsü** |
| ![Shogun Total War 1 Türkçe Yama Sefer Haritası](docs/screenshots/sefer-haritasi.jpg) | ![Shogun Total War 1 Türkçe Yama Ayarlar Menüsü](docs/screenshots/ayarlar-menusu.jpg) |

<details>
<summary>🔤 Teknik Türkçe Font Önizlemesini Göster (Tüm Font Aileleri)</summary>

<br>

![Total War: Shogun 1 Gold Türkçe Font Yaması Önizlemesi](docs/font_preview.png)

</details>

## Özellikler

- **Tek Tıkla Kurulum (Sıfır Bağımlılık):** Node.js, Python, .NET SDK veya internet bağlantısı **gerekmez.** Windows'ta yerleşik PowerShell + .NET altyapısıyla birkaç saniyede çalışır.
- **Kapsamlı Türkçe Çeviri:** `Loc\Eng\` içindeki 21 aktif metin dosyasında toplam **6.973 benzersiz ifade** (**8.221 dosya girdisi**) Türkçeye çevrilmiştir:
  - Ana menü, arayüz, ayarlar, ipuçları ve çok oyunculu metinleri (`Frontend.txt`, `global.txt`)
  - Savaş arayüzü ve hava durumu mesajları (`Battle.txt`, `Weather.txt`)
  - Sefer olayları, diplomasi, binalar ve birlik açıklamaları (`Events.txt`, `Add-on.txt`, `changes.txt`)
  - Tarihi seferler, harita ve başlangıç açıklamaları (`HistCampaigns.txt`, `Historical.txt`, `maps.txt`, `startpos.txt`)
  - Taht odası mesajları, danışman sözleri, ölüm şiirleri, eğitim metinleri ve anlatımlar (`Throne Room.txt`, `Advisor Quotes.txt`, `Death Poems.txt`, `Intro.txt`, `Outro.txt`, `Trailer.txt`, `TutorialCommon.txt`, `WarVoice.Txt`, `Herald.txt`)
- **Sorunsuz Yerel Türkçe Karakterler (`Ç ç Ğ ğ İ ı Ö ö Ş ş Ü ü`):**
  - Oyunun kullandığı **41 `MonoFont\*.bp8` bitmap font dosyasının tamamı** (`copper`, `copperb`, `machado`, `marchant` — tüm boyutlar) doğrudan bilgisayarınızdaki orijinal dosyalar üzerinden yerel olarak yamalanır.
  - `Ğ ğ İ ı Ş ş` harfleri her fontun kendi çizim kalınlığı ve yumuşatması (*anti-aliasing*) korunarak üretilir.
  - Küçük-büyük (*small-caps*) fontlarda (`copper*`, `copperb*`, `marchant*`) küçük `i` harfine tek nokta eklenip noktasız `ı` ile ayrılır; karma harfli `machado*` fontlarında küçük `i` korunup `ı` için nokta temizlenir.
- **Otomatik Yedekleme ve Geri Dönüş:** Kurulumdan önce orijinal dosyalarınız `<OyunKlasörü>\TurkishMod_Backup\` klasörüne otomatik yedeklenir; istediğiniz an `Ingilizceye_Don.bat` ile geri dönebilirsiniz.
- **Telif Haklarına Uygun Mimari:** Bu repo **hiçbir orijinal oyun dosyası (`.exe`, `.dll`, `.bp8`, `.sl`, ses/video veya İngilizce kaynak metin) içermez.** Yama betiği yalnızca kendi bilgisayarınızdaki oyun dosyalarını yerel olarak yedekleyip günceller.
- **Güvenli ve Doğrulanmış:** Format belirteçleri (`%s`, `%d`, `%C`, `%G`, `%k`, `%%`), ses yolu dosyaları (`*.sl`, `LOC_LANGUAGE_SOUND`) ve `.bp8` motor blok sınırları (`≤ 8192` bayt) kurulum sırasında otomatik doğrulanır. Orijinal `changes.txt` içindeki tekil bir yazım hatası (`post_maintained_alliance_waffle`) da düzeltilir.

## Gereksinimler

- **Windows 7 / 8 / 10 / 11** (yerleşik PowerShell & .NET Framework 4.x)
- **Total War: Shogun 1 Gold** (veya *Shogun: Total War Collection / Mongol Invasion*) kurulu olması (GOG sürümüyle test edildi).
- **Ek program veya internet bağlantısı gerekmez!**

## Kurulum (Adım Adım)

> **Not:** İndirdiğiniz klasörü **masaüstüne veya istediğiniz herhangi bir yere** çıkartıp oradan çalıştırabilirsiniz; oyun klasörünün içine kopyalamanıza **gerek yoktur.**

### Adım 1 — İndirin ve Klasöre Çıkartın
1. Bu sayfanın sağ üstündeki yeşil **`Code`** butonuna tıklayın → **`Download ZIP`** seçeneğine basın.
2. İndirdiğiniz ZIP dosyasına **sağ tıklayıp "Tümünü Ayıkla..."** diyerek masaüstüne çıkartın.  
   *(Önemli: Kurulumu ZIP dosyasının içindeyken çalıştırmayın, önce mutlaka klasöre çıkartın.)*

### Adım 2 — Kurulumu Başlatın
1. Çıkarttığınız klasörü açın ve **`Turkce_Yamayi_Kur.bat`** dosyasına çift tıklayın.
2. Ekrana mavi bir **Windows SmartScreen** uyarısı (*"Windows kişisel bilgisayarınızı korudu"*) çıkarsa: **`Ek bilgi`** → **`Yine de çalıştır`** seçeneğine tıklayın.
3. Windows yönetici izni penceresi açılırsa **`Evet`** deyin (`Program Files` altındaki oyun klasörüne yazabilmek için gerekir).

### Adım 3 — Oyun Klasörünü Seçin (Otomatik Bulma)
Kurulum aracı masaüstünden çalışsa bile **oyunu bilgisayarınızda otomatik arar** (GOG Galaxy, Steam, Windows Kayıt Defteri ve yaygın kurulum klasörleri):

- **Oyun otomatik bulunursa:** Siyah pencerede oyun klasörünün yolu görünür. Doğruysa onaylamak için sadece **`Enter`** tuşuna basın.
- **Oyun farklı bir diskte / özel bir klasördeyse** (örn. `D:\Oyunlar\...`): Otomatik olarak bir **Klasör Seçme Penceresi** açılır. İçinde **`ShogunM.exe`** dosyasının bulunduğu oyun klasörünü seçip **`Tamam`** deyin.
  - *Oyun klasörünün nerede olduğunu bilmiyorsanız:*
    - **GOG Galaxy:** Oyuna sağ tık → *Kurulumu Yönet* → *Klasörü Göster*
    - **Steam:** Oyuna sağ tık → *Yönet* → *Yerel dosyalara göz at*

### Adım 4 — Tamamlandı!
Kurulum yaklaşık **5 saniye** içinde biter ve sırasıyla:
1. Orijinal `MonoFont\*.bp8` ve `Loc\Eng\*` dosyalarınızı otomatik yedekler,
2. 41 font dosyasına Türkçe karakterleri (`Ç ç Ğ ğ İ ı Ö ö Ş ş Ü ü`) ekler,
3. Tüm oyun metinlerini **Windows-1254** kodlamasıyla Türkçeye çevirir,
4. Tüm dosyaları kontrol edip doğrular.

Ekranda **`[BASARILI] Turkce yama kuruldu ve dogrulandi!`** yazısını gördüğünüzde herhangi bir tuşa basıp pencereyi kapatın ve oyunu başlatın!

## Kaldırma (Orijinal İngilizceye Dönüş)

**`Ingilizceye_Don.bat`** dosyasına çift tıklayın (yönetici izni isterse **`Evet`** deyin). `<OyunKlasörü>\TurkishMod_Backup\` içine alınan orijinal dosyalarınız eksiksiz geri yüklenir.

## Sık Sorulan Sorular (SSS)

**Türkçe karakterler (`ş, ğ, ı, İ, ö, ü, ç`) bozuk veya kare görünüyor mu?**  
Hayır. Kurulum aracı oyunun 41 adet `MonoFont\*.bp8` bitmap fontuna tüm Türkçe karakterleri yerel olarak ekler ve metinleri Windows-1254 kodlamasıyla yazar. Yukarıdaki ekran görüntülerinde görüldüğü üzere karakterler oyunun orijinal font stiliyle kusursuz görünür.

**Steam, GOG veya farklı bir klasördeki Shogun 1 sürümünde çalışır mı?**  
Evet. Araç GOG ve Steam sürümlerini otomatik bulur; farklı bir dizinde kuruluysa açılan pencereden içinde `ShogunM.exe` olan klasörü seçmeniz yeterlidir.

**Node.js, Python veya başka bir program kurmam gerekir mi?**  
Hayır. Her Windows bilgisayarında hazır bulunan yerleşik PowerShell ve .NET altyapısını kullanır, internete bile bağlanmaz.

**Beğenmezsem veya hata olursa eski haline nasıl dönerim?**  
Kurulumdan önce orijinal dosyalarınız `<OyunKlasörü>\TurkishMod_Backup\` klasörüne otomatik yedeklenir. `Ingilizceye_Don.bat` dosyasını çalıştırdığınızda oyun saniyeler içinde orijinal İngilizce haline döner.

## Teknik Notlar

- `ShogunM.exe` dosyasına **kesinlikle dokunulmaz.**
- Oyun Batı dillerinde metinleri `MonoFont\*.bp8` (BPE sıkıştırmalı 24-bit TGA atlasları) üzerinden `byte - 0x20` doğrudan glif indekslemesiyle çizer.
- `Ç ç Ö ö Ü ü` zaten fontlarda mevcuttu; Windows-1254'te kullanılmayan `0xD0, 0xF0, 0xDD, 0xFD, 0xDE, 0xFE` yuvalarına `Ğ ğ İ ı Ş ş` harfleri yerleştirilir.
- Tüm `.bp8` blokları motorun `0x2000` (8192 bayt) sıkıştırılmış/açılmış tampon sınırına uyacak şekilde yeniden paketlenir ve geri okunarak doğrulanır.
- Çeviri terminolojisi kuralları için [docs/glossary.md](docs/glossary.md) dosyasına göz atabilirsiniz.

## Klasör Yapısı

```text
shogun-total-war-turkce-yama/
├── Turkce_Yamayi_Kur.bat        # Tek tıkla kurulum betiği (otomatik yönetici izni)
├── Ingilizceye_Don.bat          # Tek tıkla orijinal İngilizceye dönüş betiği
├── scripts/
│   └── Patcher.ps1              # Sıfır bağımlılıklı PowerShell + C# font/metin yamalayıcı
├── translations/
│   └── tr_patch.json            # Yalnızca Türkçe çeviri delta verisi (orijinal İngilizce metin yok)
├── docs/
│   ├── screenshots/             # Oyun içi ekran görüntüleri
│   │   ├── ana-menu.jpg
│   │   ├── sefer-secimi.jpg
│   │   ├── klan-secimi.jpg
│   │   ├── sefer-haritasi.jpg
│   │   └── ayarlar-menusu.jpg
│   ├── font_preview.png         # Yamalı font görsel önizlemesi
│   └── glossary.md              # Çeviri sözlüğü ve tutarlılık kuralları
├── LICENSE                      # MIT Lisansı (yalnızca bu araç ve çeviri metinleri için)
└── README.md
```

## Telif Hakkı ve Sorumluluk Reddi

Bu proje, kâr amacı gütmeyen resmi olmayan bir hayran yapımı yerelleştirme aracıdır. **Total War**, **Shogun: Total War** ve ilgili tüm oyun varlıklarının hakları **Creative Assembly** ve **SEGA**'ya aittir. Bu depoda hiçbir orijinal oyun dosyası dağıtılmaz.

Bu depodaki özgün betikler ve Türkçe çeviri metinleri **MIT Lisansı** ile paylaşılmıştır. Hata bildirimi veya çeviri iyileştirmesi için *Issue* ya da *Pull Request* açabilirsiniz.
