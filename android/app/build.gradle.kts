import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// ---------------------------------------------------------------------
// YAYIN IMZASI
// ---------------------------------------------------------------------
// Google Play'e yuklenen paket SENIN yukleme anahtarinla imzalanmali.
// Anahtar bilgileri android/key.properties dosyasindan okunur; bu dosya
// ve .jks anahtar dosyasi .gitignore'da, depoya ASLA girmez.
// Ornek: android/key.properties.example
//
// key.properties yoksa (gelistirme) yayin APK'si debug anahtariyla
// imzalanir; magazaya YUKLENEMEZ. Magaza paketi (AAB) ise anahtar yoksa
// HIC uretilmez (asagida "bundleRelease" kontrolu). Yalniz derlenebilirlik
// denemesi icin ALLOW_DEBUG_SIGNED_BUNDLE=true verilebilir (CI).
val anahtarDosyasi = rootProject.file("key.properties")
val anahtar = Properties().apply {
    if (anahtarDosyasi.exists()) load(FileInputStream(anahtarDosyasi))
}

android {
    namespace = "com.futbolcard.futbol_card"
    // flutter_secure_storage (jeton deposu) API 37 ile derlenmeyi sart
    // kosuyor; Flutter'in varsayilani 36. Bu satir olmadan Android
    // derlemesi (debug dahil) hic tamamlanmiyordu. (FAZ 7'de bulundu)
    // NOT: Bu sadece DERLEME surumu; desteklenen en dusuk Android
    // surumu (minSdk) degismiyor.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications (hatırlatmalar) şart koşuyor
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // Uygulama kimligi. Play Store'a ilk yuklemeden sonra DEGISTIRILEMEZ.
        applicationId = "com.futbolcard.futbol_card"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // 060: AdMob uygulama kimliği (varsayılan: Google'ın resmi test kimliği)
        manifestPlaceholders["admobAppId"] =
            (project.findProperty("admobAppId") as String?)
                ?: System.getenv("ADMOB_APP_ID_ANDROID")
                ?: "ca-app-pub-3940256099942544~3347511713"
    }

    signingConfigs {
        if (anahtarDosyasi.exists()) {
            create("release") {
                keyAlias = anahtar["keyAlias"] as String
                keyPassword = anahtar["keyPassword"] as String
                storeFile = file(anahtar["storeFile"] as String)
                storePassword = anahtar["storePassword"] as String
            }
        }
    }


    // 060: google_mobile_ads, webview_flutter_android eklentisini getiriyor;
    // release "lintVital" analizi o eklentide lint'in kendi hatasıyla
    // çöküyor ("Unexpected failure during lint analysis ... a bug in lint").
    // Yalnız o modülün görevlerini kapatma denemesi (3552f07) CI'da release
    // derlemesini yine kırdı; CI'da yeşil olduğu KANITLI ayar budur
    // (f63a8fa..4b14372). Dart kodu flutter analyze ve testlerle denetleniyor.
    // AGP ya da eklenti güncellenince kaldırılıp yeniden denenmeli.
    lint {
        checkReleaseBuilds = false
    }

    buildTypes {
        release {
            signingConfig = if (anahtarDosyasi.exists()) {
                signingConfigs.getByName("release")
            } else {
                logger.warn(
                    "UYARI: android/key.properties yok. Yayin derlemesi DEBUG " +
                        "anahtariyla imzalaniyor; bu paket Play Store'a yuklenemez."
                )
                signingConfigs.getByName("debug")
            }
        }
    }
}

// Magaza paketi debug anahtariyla sessizce imzalanmasin: derleme basinda dur.
gradle.taskGraph.whenReady {
    val magazaPaketi = allTasks.any { it.path == "${project.path}:bundleRelease" }
    if (magazaPaketi && !anahtarDosyasi.exists() &&
        System.getenv("ALLOW_DEBUG_SIGNED_BUNDLE") != "true"
    ) {
        throw GradleException(
            "android/key.properties yok: Play Store paketi (AAB) yukleme " +
                "anahtari olmadan uretilmez. Bkz. docs/DERLEME_REHBERI.md"
        )
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
