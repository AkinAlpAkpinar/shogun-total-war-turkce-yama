# Total War: Shogun 1 Gold — Türkçe Yama ve Yerel Font Modu

**Total War: Shogun 1 Gold** (ana oyun + *The Mongol Invasion* eklentisi) için **tam Türkçe karakter destekli (`Ç ç Ğ ğ İ ı Ö ö Ş ş Ü ü`)**, açık kaynaklı ve telif haklarına uygun Türkçe yama aracı.

![Türkçe Font Önizlemesi](docs/font_preview.png)

## Özellikler

- **Kapsamlı Çeviri:** `Loc\Eng\` içindeki 21 aktif metin dosyasında toplam **6.973 benzersiz ifade** (**8.221 dosya girdisi**) Türkçeye çevrilmiştir:
  - Ana menü, arayüz, ayarlar, ipuçları ve çok oyunculu metinleri (`Frontend.txt`, `global.txt`)
  - Savaş arayüzü ve hava durumu mesajları (`Battle.txt`, `Weather.txt`)
  - Sefer olayları, diplomasi, binalar ve birlik açıklamaları (`Events.txt`, `Add-on.txt`, `changes.txt`)
  - Tarihi seferler, harita ve başlangıç açıklamaları (`HistCampaigns.txt`, `Historical.txt`, `maps.txt`, `startpos.txt`)
  - Taht odası mesajları, danışman sözleri, ölüm şiirleri, eğitim metinleri ve anlatımlar (`Throne Room.txt`, `Advisor Quotes.txt`, `Death Poems.txt`, `Intro.txt`, `Outro.txt`, `Trailer.txt`, `TutorialCommon.txt`, `WarVoice.Txt`, `Herald.txt`)
- **Yerel Türkçe Font Desteği (`Ç ç Ğ ğ İ ı Ö ö Ş ş Ü ü`):**
  - Oyunun kullandığı **41 `MonoFont\*.bp8` bitmap font dosyasının tamamı** (`copper`, `copperb`, `machado`, `marchant` — tüm boyutlar) doğrudan bilgisayarınızdaki orijinal dosyalar üzerinden yerel olarak yamalanır.
  - `Ğ ğ İ ı Ş ş` harfleri her fontun kendi çizim kalınlığı ve yumuşatması (*anti-aliasing*) korunarak üretilir.
  - Küçük-büyük (*small-caps*) fontlarda (`copper*`, `copperb*`, `marchant*`) küçük `i` harfine tek nokta eklenip noktasız `ı` ile ayrılır; karma harfli `machado*` fontlarında küçük `i` korunup `ı` için nokta temizlenir.
- **Telif Haklarına Uygun Mimari:** Bu repo **hiçbir orijinal oyun dosyası (`.exe`, `.dll`, `.bp8`, `.sl`, ses/video veya İngilizce kaynak metin) içermez.** Yama betikleri sadece kendi yasal oyun kopyanızdaki dosyaları yerel olarak yedekleyip günceller.
- **Tek Tıkla Yedekleme & Geri Dönüş:** Kurulumdan önce orijinal dosyalarınız `<OyunKlasörü>\TurkishMod_Backup\` klasörüne otomatik yedeklenir; istediğiniz an `Ingilizceye_Don.bat` ile geri dönebilirsiniz.
- **Güvenli ve Doğrulanmış:** Format belirteçleri (`%s`, `%d`, `%C`, `%G`, `%k`, `%%`), ses yolu dosyaları (`*.sl`, `LOC_LANGUAGE_SOUND`) ve `.bp8` motor blok sınırları (`≤ 8192` bayt) otomatik doğrulanır. Orijinal `changes.txt` içindeki tekil bir yazım hatası (`post_maintained_alliance_waffle`) da kurulum sırasında düzeltilir.

## Gereksinimler

1. **Total War: Shogun 1 Gold** oyununun yasal bir kopyası (GOG sürümüyle test edildi).
2. **Node.js 18+** ([nodejs.org](https://nodejs.org) — kurulum için tek harici gereksinim; ek `npm` paketi gerekmez).

## Kurulum

1. Bu repoyu ZIP olarak indirin ve bir klasöre çıkartın (veya `git clone` ile indirin).
2. **`Turkce_Yamayi_Kur.bat`** dosyasına sağ tıklayıp **"Yönetici olarak çalıştır"** deyin.
   *(Oyun `Program Files` altında değilse normal çift tıklamak da yeterlidir.)*
3. Oyun klasörünüz (`ShogunM.exe`'nin bulunduğu yer) otomatik bulunursa onaylayın; farklı bir dizindeyse klasörü pencereye sürükleyip Enter'a basın.
4. Betik sırasıyla:
   - Orijinal `MonoFont\*.bp8` ve `Loc\Eng\*` dosyalarınızı yedekler,
   - 41 fonta Türkçe karakterleri ekler,
   - Türkçe metinleri **Windows-1254** kodlamasıyla uygular,
   - Tüm dosyaları doğrular.
5. Oyunu başlatıp Türkçe oynayabilirsiniz!

## Kaldırma (Orijinal İngilizceye Dönüş)

**`Ingilizceye_Don.bat`** dosyasını çalıştırın (oyun `Program Files` altındaysa yönetici olarak). `<OyunKlasörü>\TurkishMod_Backup\` içindeki orijinal dosyalarınız eksiksiz geri yüklenir.

## Teknik Notlar

- `ShogunM.exe` dosyasına **kesinlikle dokunulmaz.**
- Oyun Batı dillerinde metinleri `MonoFont\*.bp8` (BPE sıkıştırmalı 24-bit TGA atlasları) üzerinden `byte - 0x20` doğrudan glif indekslemesiyle çizer.
- `Ç ç Ö ö Ü ü` zaten fontlarda mevcuttu; Windows-1254'te kullanılmayan `0xD0, 0xF0, 0xDD, 0xFD, 0xDE, 0xFE` yuvalarına `Ğ ğ İ ı Ş ş` harfleri yerleştirilir.
- Tüm `.bp8` blokları motorun `0x2000` (8192 bayt) sıkıştırılmış/açılmış tampon sınırına uyacak şekilde yeniden paketlenir ve geri okunarak doğrulanır.
- Çeviri terminolojisi kuralları için [docs/glossary.md](docs/glossary.md) dosyasına göz atabilirsiniz.

## Klasör Yapısı

```text
shogun-total-war-turkce-yama/
├── Turkce_Yamayi_Kur.bat      # Otomatik kurulum betiği
├── Ingilizceye_Don.bat        # Orijinal İngilizceye dönüş betiği
├── scripts/
│   ├── patch_fonts.js         # MonoFont .bp8 Türkçe glif yamalayıcı (0 bağımlılık)
│   ├── apply_patch.js         # Windows-1254 metin yamalayıcı (0 bağımlılık)
│   └── validate.js            # Bütünlük, kodlama ve font doğrulayıcı
├── translations/
│   └── tr_patch.json          # Yalnızca Türkçe çeviri delta verisi (orijinal İngilizce metin yok)
├── docs/
│   ├── font_preview.png       # Yamalı font görsel önizlemesi
│   └── glossary.md            # Çeviri sözlüğü ve tutarlılık kuralları
├── LICENSE                    # MIT Lisansı (yalnızca bu araç ve çeviri metinleri için)
└── README.md
```

## Telif Hakkı ve Sorumluluk Reddi

Bu proje, kâr amacı gütmeyen resmi olmayan bir hayran yapımı yerelleştirme aracıdır. **Total War**, **Shogun: Total War** ve ilgili tüm oyun varlıklarının hakları **Creative Assembly** ve **SEGA**'ya aittir. Bu depoda hiçbir orijinal oyun dosyası dağıtılmaz.

Bu depodaki özgün betikler ve Türkçe çeviri metinleri **MIT Lisansı** ile paylaşılmıştır. Hata bildirimi veya çeviri iyileştirmesi için *Issue* ya da *Pull Request* açabilirsiniz.
