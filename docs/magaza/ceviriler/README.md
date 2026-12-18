# Mağaza sayfası çevirileri (yayın sürümü)

Her dil için bir dosya var. Bu dosyalardaki metinler `docs/magaza/MAGAZA_METINLERI.md` içindeki test dönemi metinlerinin ("Bu bir test sürümüdür") **yerine** geçer.

| Dosya | Dil | Play Console | App Store Connect |
|---|---|---|---|
| [tr.md](tr.md) | Türkçe | tr-TR | Turkish |
| [en.md](en.md) | İngilizce | en-US, en-GB | English (U.S.), English (U.K.) |
| [pt-BR.md](pt-BR.md) | Portekizce (Brezilya) | pt-BR | Portuguese (Brazil) |
| [es-419.md](es-419.md) | İspanyolca (Latin Amerika) | es-419 | Spanish (Mexico) |
| [es-ES.md](es-ES.md) | İspanyolca (İspanya) | es-ES | Spanish (Spain) |
| [fr-FR.md](fr-FR.md) | Fransızca | fr-FR | French |
| [de-DE.md](de-DE.md) | Almanca | de-DE | German |
| [it-IT.md](it-IT.md) | İtalyanca | it-IT | Italian |
| [id.md](id.md) | Endonezce | id | Indonesian |
| [ar.md](ar.md) | Arapça | ar | Arabic |

## Kurallar (metinler bunlara göre yazıldı)

- **Uygulama adı** her dilde "Futbol Card Arena". Marka adı çevrilmez.
- **Oyunun kendisi yalnız Türkçe ve İngilizce.** Diğer dillerdeki açıklamaların sonunda "Oyun dili: İngilizce ve Türkçe" yazar. Bu satır silinmemeli: oyuncu kendi dilinde arayüz bekleyip kötü puan vermesin.
- **Başka platform adı yok.** App Store, açıklamada "Android" geçmesini reddeder (kural 2.3.10). Bu yüzden arkadaş maçı satırı "telefonu ne olursa olsun" diye yazıldı.
- **Başka marka adı yok.** FIFA, UEFA, EA FC, Ultimate Team, eFootball gibi adlar ne metinde ne anahtar kelimelerde var. Mağazalar bunu "yanıltıcı anahtar kelime" sayar. Üretici betik bunu da denetledi.
- **Anahtar kelimeler** (yalnız App Store): virgülle ayrılır, boşluk bırakılmaz. Uygulama adındaki kelimeler (futbol, card, arena) tekrar yazılmaz; Apple onları zaten arar.
- **Karakter sınırları**: Play kısa açıklama 80, tam açıklama 4000; App Store alt başlık 30, tanıtım metni 170, anahtar kelime 100. Her dosyada sayılar yazılı ve hepsi sınırın altında. Arapça anahtar kelimelerde App Store Connect'in alan sayacını yine de kontrol et.

## Konsola girme

**Google Play Console** → uygulama → *Büyüme → Mağaza varlığı → Ana mağaza kaydı*

1. *Çevirileri yönet → Kendi çevirilerimi ekle* ile tablodaki dilleri ekle.
2. Her dilde kısa ve tam açıklamayı ilgili dosyadan yapıştır.
3. Ekran görüntüleri: Türkçe ve İngilizce dışındaki dillere İngilizce görselleri koy. Dil için ayrı görsel konmazsa Play varsayılan dili (tr-TR) gösterir; yabancı oyuncuya Türkçe görsel gitmesin.

**App Store Connect** → uygulama → sürüm sayfası (sağ üstte dil seçici)

1. Dil seçiciden dili ekle.
2. *App Information* bölümünde alt başlığı yaz. *Sürüm* sayfasında açıklamayı, tanıtım metnini ve anahtar kelimeleri yaz.
3. Ekran görüntüleri: dil için görsel yüklenmezse ana dilin görselleri kullanılır. Ana dil İngilizce değilse diğer dillere `docs/magaza/appstore/en/` görsellerini yükle.

Açıklama değişikliği App Store'da yeni sürüm incelemesiyle yayına çıkar. Tanıtım metni ise incelemesiz, istendiği an değiştirilebilir.

## Ülke seçimi (çeviriden ayrı, karar senin)

Mağaza metnini çevirmek oyunu o ülkede açmaz; hangi ülkede yayınlanacağı konsolda ayrıca seçilir. Bilinen kısıtlar:

- **Güney Kore**: oyun derecelendirme (GRAC) gerekiyor; Play'de zaten çıkarıldı.
- **Vietnam**: çevrim içi oyunlar devlet lisansı istiyor. Bu yüzden Vietnamca metin hazırlanmadı; lisans yoksa Vietnam listede kapalı kalmalı.
- **Çin**: lisans (ISBN) olmadan App Store'da yayınlanamaz; kapalı kalmalı.
- **Belçika ve Hollanda**: gerçek parayla alınan rastgele içerik (paket/sandık) yasal risk taşır. Elmasla paket açılabiliyorsa bu iki ülke için hukuki görüş almadan açma.

Bu liste hukuki görüş değildir. Yayın öncesi her ülke için konsolun gösterdiği uyarıları kontrol et.
