import com.android.build.api.variant.FilterConfiguration
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing stays out of git: android/key.properties with storeFile,
// storePassword, keyAlias and keyPassword. Without it, release builds use the
// debug key, e.g. for `flutter run --release`.
val releaseSigning = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use(::load)
}

// The merge request test app (`build_test_app` in .gitlab-ci.yml), beside the store app.
val testApp = System.getenv("SELDON_TEST_APP") == "1"

android {
    namespace = "de.dominikkuenkele.seldon"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        compose = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "de.dominikkuenkele.seldon"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appLabel"] = "Seldon"
    }

    signingConfigs {
        if (!releaseSigning.isEmpty) {
            create("release") {
                storeFile = rootProject.file(releaseSigning.getProperty("storeFile"))
                storePassword = releaseSigning.getProperty("storePassword")
                keyAlias = releaseSigning.getProperty("keyAlias")
                keyPassword = releaseSigning.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".dev"
            manifestPlaceholders["appLabel"] = "Seldon Dev"
        }
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            vcsInfo.include = false
            if (testApp) {
                applicationIdSuffix = ".test"
                manifestPlaceholders["appLabel"] = "Seldon Test"
            }
        }
    }

    // F-Droid rejects this blob: it is encrypted with a Google key, so nobody else can read it.
    dependenciesInfo {
        includeInApk = false
        includeInBundle = false
    }
}

// The compiled baseline profile isn't byte-for-byte reproducible, which F-Droid's
// verification of our signed APK needs.
tasks.configureEach {
    if (name.contains("ArtProfile")) enabled = false
}

// Replaces Flutter's ABI × 1000 + build number (see frontend/CLAUDE.md, Android).
val abiDigits = mapOf("armeabi-v7a" to 1, "arm64-v8a" to 2, "x86_64" to 4)
androidComponents {
    onVariants { variant ->
        variant.outputs.forEach { output ->
            val abi = output.filters.find { it.filterType == FilterConfiguration.FilterType.ABI }?.identifier
            output.versionCode.set(flutter.versionCode * 10 + (abiDigits[abi] ?: 9))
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

// The maplibre plugin asks for 13.5.+, which would change with every MapLibre release and
// break reproducible builds.
configurations.configureEach {
    resolutionStrategy.force("org.maplibre.gl:android-sdk-opengl:13.5.3")
}

dependencies {
    // Credential Manager alone, without its Google Play Services bridge.
    implementation("androidx.credentials:credentials:1.6.0")
    implementation("androidx.glance:glance-appwidget:1.2.0")
    implementation("androidx.work:work-runtime-ktx:2.11.2")
}
