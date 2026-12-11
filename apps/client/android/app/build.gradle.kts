import java.util.Properties
import java.io.FileInputStream
plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.billingbaba.app"
    // permission_handler_android 14 requires API 37. Flutter's default is still 36.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)  
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.billingbaba.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    // Release signing comes from android/key.properties (git-ignored). When it or
    // the keystore it names is missing, fall back to the debug key so local
    // builds still work; such APKs cannot be uploaded to Play or installed over
    // a Play-signed build.
    val keystorePropertiesFile = rootProject.file("key.properties")
    val keystoreProperties = Properties()
    if (keystorePropertiesFile.exists()) {
        FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
    }
    val releaseStoreFile = file(keystoreProperties["storeFile"] ?: "flutter-app-key.keystore")
    val hasReleaseKeystore = keystorePropertiesFile.exists() && releaseStoreFile.exists()
    if (!hasReleaseKeystore) {
        logger.warn(
            "WARNING: Release keystore not found (android/key.properties -> ${releaseStoreFile.path}). " +
                "Signing with the DEBUG key — this build is not for Play Store upload.",
        )
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = keystoreProperties["storePassword"] as String?
                keyAlias = keystoreProperties["keyAlias"] as String?
                keyPassword = keystoreProperties["keyPassword"] as String?
            }
        }
    }

    val appSigningConfig =
        if (hasReleaseKeystore) signingConfigs.getByName("release") else signingConfigs.getByName("debug")

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true

            signingConfig = appSigningConfig
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
        debug {
            // Sign debug builds with the release key when available so they can
            // be installed over release builds.
            signingConfig = appSigningConfig
        }
    }

}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
