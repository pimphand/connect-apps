plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Plugin Google Services (Firebase Messaging) diterapkan **hanya kalau `google-services.json`
// ada**. Berkas itu rahasia per project dan tidak ikut di repo; menerapkan pluginnya tanpa
// berkas tersebut membuat build gagal, sehingga membangun aplikasi tanpa konfigurasi Firebase
// harus tetap mungkin — fitur notifikasi tinggal tidak aktif (lihat
// `lib/core/notifications/push_notifications.dart`).
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

android {
    namespace = "com.example.owjek"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // `flutter_local_notifications` memakai API `java.time`, yang butuh desugaring agar
        // jalan di Android lama. Wajib sejak plugin versi 10, walaupun notifikasi terjadwal
        // tidak dipakai.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Id pemasangan terpisah dari aplikasi penumpang: kedua aplikasi harus bisa dipasang
        // berdampingan di satu perangkat untuk uji E2E (§19), dan agar penyimpanan aman token
        // driver tidak pernah bertabrakan dengan milik penumpang.
        // `namespace` sengaja dibiarkan (`com.example.owjek`) supaya kelas R dan
        // `MainActivity` hasil `flutter create` tidak perlu dipindahkan.
        applicationId = "id.connect.driver"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Plugin notifikasi memerlukan Android 7.0 (API 24) ke atas.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        // Metode aplikasi melewati batas 64K setelah plugin notifikasi masuk.
        multiDexEnabled = true
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            // Enable R8 code shrinking, obfuscation, and resource shrinking
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }


}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Pustaka desugaring untuk `java.time` (lihat `isCoreLibraryDesugaringEnabled` di atas).
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
