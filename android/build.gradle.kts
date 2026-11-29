allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// 060: google_mobile_ads, webview_flutter_android eklentisini getiriyor.
// AGP 9.3.1'in release "lintVital" analizi YALNIZ bu eklentide lint'in kendi
// hatasıyla çöküyor ("Unexpected failure during lint analysis ... this is a
// bug in lint"; CI, :webview_flutter_android:lintVitalAnalyzeRelease).
// Yalnız o modülün lintVital görevleri kapatılır; uygulamanın ve diğer
// eklentilerin release lint denetimi AÇIK kalır. AGP ya da eklenti
// güncellenince bu blok kaldırılıp yeniden denenmeli.
subprojects {
    if (name == "webview_flutter_android") {
        tasks.matching { it.name.startsWith("lintVital") }.configureEach { enabled = false }
    }
}
