import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Android starts FCM before Dart runs, so Firebase needs its options as resources.
// Take them from the same --dart-define values instead of google-services.json.
val dartDefines: Map<String, String> =
    (findProperty("dart-defines") as String?).orEmpty().split(",").filter { it.isNotEmpty() }
        .map { String(Base64.getDecoder().decode(it)) }
        .filter { "=" in it }
        .associate { it.substringBefore("=") to it.substringAfter("=") }

android {
    namespace = "com.example.reresik"
    // flutter_local_notifications needs at least 37.
    compileSdk = maxOf(37, flutter.compileSdkVersion)
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        resValues = true
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.fpmobile.reresik"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        mapOf(
            "google_app_id" to "FIREBASE_APP_ID",
            "google_api_key" to "FIREBASE_API_KEY",
            "gcm_defaultSenderId" to "FIREBASE_MESSAGING_SENDER_ID",
            "project_id" to "FIREBASE_PROJECT_ID",
        ).forEach { (resource, define) ->
            dartDefines[define]?.takeIf { it.isNotEmpty() }?.let { resValue("string", resource, it) }
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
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
