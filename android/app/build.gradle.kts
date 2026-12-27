plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val atlasKeystore = System.getenv("ATLAS_KEYSTORE")

android {
    namespace = "dev.semorai.deadlockatlas"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "dev.semorai.deadlockatlas"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (atlasKeystore != null) {
            create("atlasRelease") {
                storeFile = file(atlasKeystore)
                storePassword = System.getenv("ATLAS_KEY_PASSWORD")
                keyAlias = System.getenv("ATLAS_KEY_ALIAS") ?: "atlas"
                keyPassword = storePassword
            }
        }
    }

    buildTypes {
        debug { applicationIdSuffix = ".debug" }
        release {
            // Unsigned source builds can be signed independently by their distributors.
            signingConfig = signingConfigs.findByName("atlasRelease")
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
