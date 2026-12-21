plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.mflip.game"

    // Pinned explicitly (not `flutter.*Version`) so a Flutter SDK upgrade can
    // never silently move the Play Store API-level baseline.
    compileSdk = 36

    // NDK r28+ produces 16 KB-aligned ELF segments by default, which Google
    // Play requires for apps targeting Android 15+ devices with 16 KB pages.
    // Matches Flutter 3.38's default (`flutter.ndkVersion`).
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.mflip.game"
        resValue("string", "mflip_pgs_project", providers.gradleProperty("mflipPgsProjectId").orElse("").get())
        resValue("string", "mflip_pgs_web_client", providers.gradleProperty("mflipPgsWebClientId").orElse("").get())
        manifestPlaceholders["mflipAdMobAppId"] = providers.gradleProperty("mflipQaAdMobAppId")
            .getOrElse("ca-app-pub-3940256099942544~3347511713")
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // ABIs: no `ndk { abiFilters }` on purpose. Flutter's default release
        // ABI set (armeabi-v7a, arm64-v8a, x86_64) is kept intact:
        //   - arm64-v8a: Android phones/tablets (Play 64-bit requirement).
        //   - x86_64:    Google Play Games on PC (shared AAB) and emulators.
        // Narrowing this list would drop a target platform. An explicit
        // abiFilters block would also conflict with `--split-per-abi`.
    }

    packaging {
        jniLibs {
            // Keep native libraries uncompressed and page-aligned inside the
            // APK/AAB (no extraction at install time). Required for 16 KB
            // page-size devices; AGP 8.5.1+ performs the 16 KB zip alignment.
            useLegacyPackaging = false
        }
    }

    buildTypes {
        release {
            // Release signing is intentionally NOT configured in Phase 1.
            // The debug key keeps `flutter run --release` working locally.
            // A later release phase must load the upload keystore from an
            // untracked key.properties (gitignored) or CI secrets. Never
            // commit keystores, passwords or key.properties.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("com.google.android.gms:play-services-games-v2:21.0.0")
}
