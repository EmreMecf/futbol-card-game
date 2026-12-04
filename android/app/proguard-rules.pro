# =====================================================================
# R8 (kod küçültme) koruma kuralları — yalnız RELEASE derlemesi
# =====================================================================
# Flutter bu dosyayı varsa release derlemesine kendiliğinden ekler
# (FlutterPlugin: android/app/proguard-rules.pro). Kod küçültme açık
# kalır; burada yalnız çalışma anında İSİMLE aranan sınıflar korunur.

# ---------------------------------------------------------------------
# WorkManager veritabanı (açılışta çökme, 4 Aralık 2026)
# ---------------------------------------------------------------------
# google_mobile_ads → play-services-ads → androidx.work. WorkManager
# uygulama açılırken (androidx.startup.InitializationProvider) Room
# veritabanını kurar; Room üretilen "<Veritabanı>_Impl" sınıfını isimle
# bulur. R8 bu sınıfı yeniden adlandırınca uygulama Flutter çizilmeden
# çöküyordu (siyah ekran, sonra kapanma):
#   Failed to create an instance of androidx.work.impl.WorkDatabase
# Emülatörde Android 11/14/15'te birebir görüldü (android-emulator.yml).
-keep class androidx.work.impl.WorkDatabase_Impl { <init>(); }
-keep class * extends androidx.room.RoomDatabase { <init>(); }
