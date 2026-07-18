plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.quiz_app.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        multiDexEnabled = true
        applicationId = "com.quiz_app.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Production hardening:
    //   * R8 (minification + obfuscation) is on for the release variant so
    //     the APK is smaller and reverse-engineering is harder.
    //   * Resource shrinking drops unused drawables / strings.
    //   * ProGuard rules are loaded from `proguard-rules.pro` to keep
    //     reflection-using libs (Firebase, Flutter, etc.) intact.
    //
    // NOTE: Replace `signingConfig = signingConfigs.getByName("debug")` with
    // a real release keystore before publishing to Google Play. The debug
    // fallback is only here so `flutter run --release` keeps working.
    buildTypes {
        release {
            // TODO(release): Replace with a real release signing config —
            // see `android/key.properties.template` and the Flutter
            // signing guide at https://flutter.dev/to/deploy-android.
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
