# Futbol Card Arena · Oyuncu denemeleri

Bu sürüm geliştirme dalında çalışır. Uygulama kodunu, gerçek oyuncuları, satın alımları veya canlı veritabanını değiştirmez. Test kataloğu Türkçe ekran metinlerini kullanır. İki farklı iş vardır.

## Neyi ölçüyor?

* **Chrome** yeni bir hesap açar, eğitimden çıkışı önce iptal eder, sonra onaylar. Arama sırasında antrenman seçeneğini bekler, iki maç oynar ve ana sayfaya dönüşü kontrol eder. Bu akışta oynanabilir ilk kartı betik seçer. Sunucu ve PostgreSQL geçicidir. Test hesabı bilgileri sahte ve her oturum farklıdır.
* **Akademi** gerçek Flutter bileşenini yerel deneme hesabıyla açar. Üç boyutta ilk dersi denetler. Kayıtlı adımın ekran yeniden oluşturulduğunda geri yüklenmesini sınar. Qwen2.5 1.5B Instruct Q4_K_M, toplam 10 farklı profil yönergesi alır. Her biri dokuz dersi ve ilk dersin seçenekleri karıştırılmış bir tekrarını oynar. Bir seçim, tek başına bir oyuncu oturumu sayılmaz. Yalnızca Türkçe arayüz metinleri, kartlar, maliyet ve seçilebilir eylemler kullanılır. Uygun mevkiyi başta test aracı seçer. Model kart ve taktik seçer. Model piksel okumaz. Test aracı seçimi ekranda uygular, ekrandaki yanıtı kaydeder. Modelin çıkarımı aynı çalıştırıcıda yapılır. Yanıtlar harfi değiştirmeyecek şekilde sınırlandırılmıştır.

Test kapsamının dışında kalanlar arasında gerçek D1/D7 geri dönüş, bir insanın oyunu bırakması, canlı eşleştirme hızı, fiziksel cihaz performansı ve satış var. Hata ve oynanış zorluğunu ayırmak için model davranışını küçük bir gönüllü grubunda kontrol edin. İlk açılıştan beri geçen birinci ve yedinci günlerde açılışı ve tamamlanan eğitim dışı maçı ayrı sayın. Deneme hesaplarını istatistiklerden çıkarın.

## Çalıştırma

- `.github/workflows/arena-playtest.yml` içindeki dal ve yol koşulları yalnızca deney dalına yapılan ilgili değişikliklerde çalışır. Ana dalda kendiliğinden yayın yapmaz. İş akışı varsayılan dalda yokken Actions arayüzünde elle çalıştırma seçeneği görünmeyebilir.
- Deney dalında oyun kodunda veya testlerde bir değişikliği normal bir commit ile gönderdiğinizde iki iş de çalışır. İlk derste iki yönergeyi karşılaştıran 20 çift için commit başına `lab: first` ekleyin. Yalnız Akademi değişikliği için commit başına `lab:`, yalnız Chrome değişikliği için `browser:` eklenebilir. Aynı dalda yeni bir koşu öncekini durdurur.
- Çıktılar Actions iş özetinde ve indirilebilir `academy-playtest` / `chrome-playtest` arşivlerinde tutulur. Süre yedi gündür. Arşivden kalıcı saklamak istediğiniz raporu bu süre içinde alın.
- Bağımlılıklar ve komutlar ilgili iş akışındadır. Flutter ve ortak modeller hazırsa, depo kökünden `ARENA_MODEL=/mutlak/yol/player.gguf flutter test --reporter expanded --timeout 25m tool/arena_lab/academy_test.dart` çalışır. Modelin dosya özetini iş akışındaki değerle doğrulayın. Ardından `python tool/arena_lab/report.py` ile raporu yeniden oluşturun. Python ortamında llama-cpp-python CPU paketi olmalıdır.
- Chrome testi yalnızca 127.0.0.1 API adresiyle çalışır. CI, var olan geçici veritabanı betiğini ayrı bir hedef dosya ile çağırır. Betikteki portlar yalnız test ortamında kullanılmalıdır.

## Çıktının yorumu

| Alan | Ne gösteriyor? |
| --- | --- |
| trace.jsonl | Modelin gördüğü metin, sıralı hamleler, profil numarası, tohum, seçimi ve Flutter yanıtı |
| paired.jsonl / karsilastirma.md | İki farklı yönerge için aynı tohum ve seçeneklerle yapılan ilk ders karşılaştırması. Yalnız modele sunulan metin değiştirilir. Uygulama aynı kalır. |
| rapor.md | Dokuz derste profil ve ders toplamları. On ek sunum ayrı hesaplanır |
| before.png / result.png | 390 × 844 boyutunda ilk dersin kontrollü denemesi |
| report.json | Tarayıcıdaki adımlar, atlama kodu, bot seçeneğini bekleme ve ikinci maç açılışı |
| pass | Alıştırma başarıyla geçildi |
| win_retry | Tur kazanıldı ama alıştırma başka bir hedef istedi |
| retry | Diğer başarısız deneme |
| position | Kart, o dersin istediği mevkiye uymadı |

İlk çalışma kayıtları [tam eğitim](https://github.com/EmreMecf/futbol-card-game/actions/runs/51183931795) ve [eğitimi atlama](https://github.com/EmreMecf/futbol-card-game/actions/runs/51185221815). Tam eğitim, projenin mevcut `bash scripts/uctan-uca-test.sh` testidir. [100 model seçimi](https://github.com/EmreMecf/futbol-card-game/actions/runs/51185658078) ayrıca kaydedildi. Tam eğitim betiği doğru cevapları bilir. Profil koşularına dahil değildir.
