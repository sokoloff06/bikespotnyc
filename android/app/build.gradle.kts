import java.util.Base64
import java.io.File

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    id("com.google.firebase.firebase-perf")
    id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android Gradle plugin.
    id("dev.flutter.flutter-gradle-plugin")
}

val flutterRoot = rootProject.projectDir.parentFile
fun readSecret(filename: String): String? {
    val f = File(flutterRoot, filename)
    return if (f.exists()) f.readText().trim() else null
}

// Auto-decode Base64 Keystore to android/keystore.jks
val keystoreFile = rootProject.file("keystore.jks")
val keystoreBase64 = readSecret("ANDROID_KEYSTORE_BASE64.txt")
if (keystoreBase64 != null && !keystoreFile.exists()) {
    try {
        val decoded = Base64.getDecoder().decode(keystoreBase64.replace("\\s+".toRegex(), ""))
        keystoreFile.writeBytes(decoded)
    } catch (e: Exception) {
        println("Warning: Could not decode ANDROID_KEYSTORE_BASE64.txt")
    }
}

// Auto-copy Google Services JSON to android/app/google-services.json
val googleServicesDest = file("google-services.json")
val googleServicesSrc = readSecret("GOOGLE_SERVICES_JSON.txt")
if (googleServicesSrc != null && !googleServicesDest.exists()) {
    googleServicesDest.writeText(googleServicesSrc)
}

android {
    namespace = "com.visokolov.bikespotnyc"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.visokolov.bikespotnyc"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            // Check if running in a CI environment
            val isCi = System.getenv("CI") != null
            if (isCi) {
                storeFile = file(System.getenv("KEYSTORE_PATH") ?: "$rootDir/keystore.jks")
                storePassword = System.getenv("KEYSTORE_PASSWORD")
                keyAlias = System.getenv("KEY_ALIAS")
                keyPassword = System.getenv("KEY_PASSWORD")
            } else {
                keyAlias = readSecret("ANDROID_KEYALIAS_NAME.txt")
                keyPassword = readSecret("ANDROID_KEYALIAS_PASS.txt")
                storeFile = keystoreFile
                storePassword = readSecret("ANDROID_KEYSTORE_PASS.txt")
            }
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
//            signingConfig = signingConfigs.getByName("release")
            signingConfig = signingConfigs.getByName("release")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

flutter {
    source = "../.."
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
    }
}
