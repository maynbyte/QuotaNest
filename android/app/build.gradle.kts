plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}
val signed = System.getenv("QUOTANEST_KEYSTORE") != null
android {
    namespace = "app.quotanest.meter"
    compileSdk = 35
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    defaultConfig {
        applicationId = "app.quotanest.meter"
        minSdk = 26
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }
    signingConfigs {
        if (signed) create("production") {
            val storePass = System.getenv("QUOTANEST_STORE_PASSWORD")
            storeFile = file(System.getenv("QUOTANEST_KEYSTORE"))
            storePassword = storePass
            keyAlias = System.getenv("QUOTANEST_ALIAS") ?: "quotanest"
            keyPassword = System.getenv("QUOTANEST_KEY_PASSWORD") ?: storePass
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (signed) "production" else "debug")
        }
    }
}
flutter { source = "../.." }
