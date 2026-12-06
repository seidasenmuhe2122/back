import java.util.Properties

plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val admobAppId = providers.gradleProperty("ADMOB_APP_ID")
    .orElse(providers.environmentVariable("ADMOB_APP_ID"))
    .orNull?.trim().orEmpty()
val admobEnabledForBuild = providers.gradleProperty("VEN_APP_ADS_ENABLED")
    .orElse(providers.environmentVariable("VEN_APP_ADS_ENABLED"))
    .orNull?.equals("true", ignoreCase = true) == true
val validAdmobAppId = Regex("^ca-app-pub-\\d{16}~\\d{10}$").matches(admobAppId)
if (admobEnabledForBuild && !validAdmobAppId) {
    throw GradleException("AdMob release build requires a valid ADMOB_APP_ID (ca-app-pub-...~...).")
}

val releaseSigningPropertiesFile = rootProject.file("key.properties")
val releaseSigningProperties = Properties()
if (releaseSigningPropertiesFile.exists()) {
    releaseSigningPropertiesFile.inputStream().use {
        releaseSigningProperties.load(it)
    }
}
android {
    namespace = "com.venapp.app"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.venapp.app"
        minSdk = 24
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["admobApplicationId"] = if (admobEnabledForBuild) admobAppId else ""
    }

    signingConfigs {
        create("release") {
            keyAlias = releaseSigningProperties.getProperty("keyAlias")
            keyPassword = releaseSigningProperties.getProperty("keyPassword")
            storeFile = releaseSigningProperties.getProperty("storeFile")
                ?.let { rootProject.file(it) }
            storePassword = releaseSigningProperties.getProperty("storePassword")
        }
    }

    buildTypes {
        debug {
            manifestPlaceholders["admobApplicationId"] =
                "ca-app-pub-3940256099942544~3347511713"
        }
        release {
            manifestPlaceholders["admobApplicationId"] =
                if (admobEnabledForBuild) admobAppId else ""
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.work:work-runtime:2.12.0")
}

gradle.taskGraph.whenReady {
    val isReleaseBuild = allTasks.any {
        it.project == project && it.name.contains("Release", ignoreCase = true)
    }
    if (isReleaseBuild) {
        val missingSigningValues = listOf(
            "storeFile",
            "storePassword",
            "keyAlias",
            "keyPassword",
        ).filter { releaseSigningProperties.getProperty(it).isNullOrBlank() }
        val storePath = releaseSigningProperties.getProperty("storeFile")
        if (missingSigningValues.isNotEmpty() ||
            storePath.isNullOrBlank() ||
            !rootProject.file(storePath).isFile
        ) {
            throw GradleException(
                "Release build blocked: configure a valid " +
                    "android/key.properties and release keystore."
            )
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
