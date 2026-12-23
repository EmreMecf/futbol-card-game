# V2 geliştirme planı (taslak, 23.12.2026)

Hiçbiri uygulanmadı. Her aşama ayrı onayla başlar.

## İlkeler

- Oyuncu verisi silinmez; veritabanı değişiklikleri eski uygulama sürümüyle uyumlu olur.
- Yeni özellik sunucu anahtarıyla kapalı gelir, önce test ortamında açılır.
- Güç satılmaz. Gerçek para ve reklam değişikliği ayrı onay ister.
- Özellik seçimi ölçüme dayanır: 1. ve 7. gün geri dönüş, ilk maçı bitirme, maç başına çökme.

## 1.0.2 — Hızlı düzeltme

1. Bu daldaki beş düzeltme.
2. Ana daldaki ödeme, reklam ve kartsız hesap düzeltmeleri (`a0aca14`).
3. Android uygulama adının düzeltilmesi.

**Bitti sayılır:** iPhone ve Android'de giriş, maç, uçak modu aç-kapa ve ödeme sırasında uygulamayı kapatma denenmiş olmalı.

## 1.1 — Güven ve ölçüm

| İş | Neden | Senden gereken |
|---|---|---|
| Şifre sıfırlama | Şifresini unutan oyuncu hesabını kaybediyor | E-posta gönderim servisi hesabı |
| Çökme takibi | Yayındaki hatalar görünmüyor | Servis seçimi, gizlilik metni ve mağaza formu |
| Güncelleme uyarısı | Bozuk sürüm geri çekilemiyor | Yok |
| Canlı sürüm bilgisi ve erişim alarmı | Hangi sunucu sürümü çalışıyor bilinmiyor | Alarm e-postası |
| Oyun uçlarına oyuncu başına sınır | Kötüye kullanım | Yok |
| Paket açmada tekrar koruması | Çift harcama ihtimali | Yok |
| Gerçek cihazda hız ve bellek ölçümü | Hiç ölçülmedi | Orta seviye Android telefon |
| Test ortamında yük testi | Kapasite bilinmiyor | Yok |

## 1.2 — Geri dönüş

- **İsteğe bağlı bildirim:** sandık hazır, enerji doldu, arkadaş daveti. Günde en fazla iki.
- **Yeni oyuncu akışı:** akademi ve ilk maç, 1.0.1'in gerçek hunisine göre kısaltılır. Oyun testi dalındaki model denemesi ipucu verir ama gerçek oyuncu yerine geçmez.
- **Enerji ve reklam dengesi:** 10 enerji, 30 dakika ve geçiş reklamı sıklığı gerçek veriyle ayarlanır.

## 2.0 — Yeni içerik

Öncelik sırası öneridir; 1.1 ölçümleri değiştirebilir.

1. **Haftalık turnuva:** sabit katılım, kozmetik ve altın ödülü. Mevcut maç motorunu kullanır.
2. **Takım (kulüp):** ortak haftalık hedef, takım sıralaması. Sohbet ilk sürümde yok; denetim yükü getirir.
3. **Tek oyunculu yolculuk:** botlara karşı bölümler. Oyuncu az olduğu saatlerde de oyun sunar.
4. **Maç tekrarı ve paylaşımı:** kayıtlı hamlelerden, sunucu yükü az.
5. **Yeni sezon temaları:** yalnız kozmetik.

## Riskler

| Risk | Önlem |
|---|---|
| Az oyuncuda turnuva ve takım boş kalır | Önce bot destekli yolculuk; oyuncu eşiği aşılınca turnuva |
| Tek sunucu örneği (bildirimler ve sınırlar bellekte) | Birden çok örneğe geçmeden önce ortak depo |
| Ekonomi şişmesi | Yeni ödülden önce simülasyon |
| Eski sürüm uyumu | Sunucu en az bir önceki uygulama sürümünü destekler |

## Karar bekleyenler

1. E-posta gönderim servisi.
2. Çökme takibi servisi.
3. 2.0'da ilk özellik: yolculuk mu, turnuva mı?
