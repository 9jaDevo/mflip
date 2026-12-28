import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val production = providers.gradleProperty("mflipProduction").orNull == "true"
val definitions = providers.gradleProperty("dart-defines").orElse("").get()
    .split(",").filter { it.isNotEmpty() }.map {
        String(Base64.getDecoder().decode(it), Charsets.UTF_8)
    }.associate { it.substringBefore("=") to it.substringAfter("=", "") }
val signingFile = rootProject.file("key.properties")
val uploadKey = Properties()
if (production) {
    require(signingFile.isFile) { "Production requires android/key.properties and the existing upload key." }
    signingFile.inputStream().use { uploadKey.load(it) }
    for (field in listOf("storeFile", "storePassword", "keyAlias", "keyPassword")) {
        require(!uploadKey.getProperty(field).isNullOrBlank()) { "Upload signing property missing: $field" }
    }
    require(rootProject.file(uploadKey.getProperty("storeFile")).isFile) { "Upload keystore file unavailable." }
    require(definitions.keys.none { it.startsWith("MFLIP_QA_") || it.endsWith("_QA") } &&
        definitions["MFLIP_FIREBASE_EMULATOR_HOST"].isNullOrEmpty() &&
        definitions["MFLIP_RC_TEST_KEY"].isNullOrEmpty() &&
        definitions["MFLIP_TELEMETRY_QA_PROJECT"].isNullOrEmpty() &&
        !providers.gradleProperty("mflipQaAdMobAppId").isPresent) {
        "QA service configuration cannot be used for production."
    }
    for (field in listOf("PROJECT_ID", "APP_ID", "API_KEY", "SENDER_ID")) {
        require(!definitions["MFLIP_FIREBASE_$field"].isNullOrBlank()) { "Missing production Firebase setting: $field" }
    }
    require(!definitions.getValue("MFLIP_FIREBASE_PROJECT_ID").startsWith("demo-")) { "Demo Firebase project cannot be used for production." }
}
val productionAdId = providers.gradleProperty("mflipProductionAdMobAppId").orNull
if (production) require(productionAdId != null &&
    Regex("ca-app-pub-[0-9]{16}~[0-9]{10}").matches(productionAdId) &&
    !productionAdId.startsWith("ca-app-pub-3940256099942544~")) {
    "Supply the approved production AdMob application ID. Sample IDs are forbidden in production."
}

android {
    signingConfigs {
        if (production) create("upload") {
            storeFile = rootProject.file(uploadKey.getProperty("storeFile"))
            storePassword = uploadKey.getProperty("storePassword")
            keyAlias = uploadKey.getProperty("keyAlias")
            keyPassword = uploadKey.getProperty("keyPassword")
        }
    }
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
        manifestPlaceholders["mflipAnalyticsDeactivated"] = true
        applicationId = "com.mflip.game.competition"
        resValue("string", "mflip_pgs_project", providers.gradleProperty("mflipPgsProjectId").orElse("").get())
        resValue("string", "mflip_pgs_web_client", providers.gradleProperty("mflipPgsWebClientId").orElse("").get())
        manifestPlaceholders["mflipAdMobAppId"] = if (production) productionAdId!! else providers.gradleProperty("mflipQaAdMobAppId")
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
        debug {
            manifestPlaceholders["mflipAnalyticsDeactivated"] = false
        }
        release {
            manifestPlaceholders["mflipAnalyticsDeactivated"] = true
            // QA optimized builds use the local debug key.
            signingConfig = signingConfigs.getByName(if (production) "upload" else "debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("com.google.android.gms:play-services-games-v2:21.0.0")
}

