# İlk oturum: altı senaryo

Tarih: 25.12.2026. **Bunlar otomatik senaryolardır; insan testi değildir.** Süreler yerel sunucuda robotla ölçüldü.
Robot düşünmez ve animasyon izlemez; gerçek oyuncunun süresi daha uzundur. Ölçülmeyen süre "ölçülmedi" yazar.

| Senaryo | İlk takılma | Süre | Yanlış yönlendirme | Toparlanma | Sonraki net hedef |
|---|---|---|---|---|---|
| Yeni, deneyimsiz | İlk aramada boş kuyruk | Rakip 14 sn; maç robotla 71 sn | Yok. Eskiden akademiden ayrılmak "serbest hamle yaptı" sayılıyordu; düzeldi (117) | Yeni oyuncuya -2 seviyesinde rakip gelir | Maç sonunda Günün Maçı |
| Öğreticiyi atlayan | Taktikleri bilmeden ilk maç | Ölçülmedi | Atlayan "bitirdi" görünmez; nedeni ayrı saklanır | Ayarlar → Kaptan Akademisi → kaldığın yerden devam | Ana düğme MAÇA BAŞLA |
| Üst üste kaybeden | İki yenilgi | İki maç | Yok | Sonraki bot -2 seviyesine iner. Araya giren beraberlik seriyi bozmaz | Enerji biterse enerji istemeyen Günün Maçı |
| Zayıf bağlantılı | Aramanın geç gelen cevabı | Yeniden deneme 1, 2, 4, 8, en çok 10 sn | Geç cevap iptalden sonra maça sokuyordu; düzeldi (113) | Aynı maça, aynı tura döner. Sunucu maç ortasında kapatılıp açıldı, maç bitti | Etkinlik kutusunda "yeniden dene"; öteki kutular çalışır |
| Güçlü kadrolu | Kolay rakip | Ölçülmedi | Seviye kadroya göre değil, son sonuçlara göre belirlenir | Üç galibiyetten sonra +1 seviye; Master üstünde bir basamak daha | Maç Serisi ve sıralama |
| Eski sürümden dönen | Ana sayfanın değişmesi | Ölçülmedi | Uzun akademide 5. derste kalan başa dönmez | Hesap, kart ve yarım maç korunur | Üç gün oynamayana Günün Maçı önerilir |

## Kabul testleri

| Senaryo | Ölçülebilir koşul | Test |
|---|---|---|
| Yeni | Rakip 11-18 sn içinde gelir, maç biter, hata kaydı yok | `tool/ekonomi/bot_e2e.mjs` |
| Yeni | "Serbest hamle" yalnız hamle yapanda yazılır | `database/tests/117_onboarding_path_test.sql` |
| Atlayan | Çıkış nedeni ve ders numarası saklanır, başka cihazdan okunur | `test/ui_v21/v21_academy_short_test.dart`, `bot_e2e.mjs` |
| Kaybeden | `GGGMM` ve `GGGMBM` geçmişinde seviye -2 | `database/tests/108_match_rivals_test.sql` |
| Kaybeden | Enerji yokken ana düğme enerjisiz maçı önerir ve nedenini yazar | `test/ui_v21/v21_hub_states_test.dart` |
| Zayıf bağlantı | Beş saniyeyi aşan cevap yeni aramayı etkilemez; iptal kesindir | `test/matchmaking_view_model_test.dart`, `bot_e2e.mjs` |
| Zayıf bağlantı | Aynı anahtarla yinelenen paket bir kez öder, aynı kartları verir | `bot_e2e.mjs` |
| Güçlü | Üç galibiyetten sonra seviye 1; kazanma oranı eskisinden düşük değil | `108_match_rivals_test.sql`, `tool/ekonomi/bot_denge.sh` |
| Dönen | 110 öncesi veritabanında hiçbir eski satır değişmez, yarım maç biter | `scripts/yukseltme-testi.sh 107` |

## İnsan testinde bakılacaklar

Beş gönüllü, yönlendirme yapmadan: ilk duraksama anı, "şimdi ne yapacağım" sorusu, taktik düğmesini anlama, ikinci
maça kendiliğinden başlama. Bu dört soruya otomatik test cevap veremez.
