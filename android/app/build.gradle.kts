// The ezpod pod app: a fullscreen WebView of the Mac agent's UI, plus phone sensors.
// No AndroidX dependencies: plain platform APIs keep it tiny.
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "dev.ezpod.pod"
    compileSdk = 35
    defaultConfig {
        applicationId = "dev.ezpod.pod"
        minSdk = 31          // Android 12 (the Galaxy F41)
        targetSdk = 35
        versionCode = 1
        versionName = "0.1.0"
    }
    buildTypes {
        release { isMinifyEnabled = false }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}
