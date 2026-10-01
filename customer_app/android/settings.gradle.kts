pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.1.0" apply false
    // Dipakai untuk membaca `google-services.json` (Firebase). Didaftarkan di sini dengan
    // `apply false` supaya bisa diterapkan **bersyarat** di modul app —`google-services.json`
    // adalah rahasia per project dan tidak ikut di repo, dan plugin ini menggagalkan build
    // kalau berkasnya tidak ada. Pola ini sama dengan `driver_app`.
    id("com.google.gms.google-services") version("4.4.4") apply false
    id("org.jetbrains.kotlin.android") version "2.4.0" apply false
}

include(":app")
