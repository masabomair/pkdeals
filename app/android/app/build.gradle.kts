plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "pk.dealsapp.pk_deals"
    compileSdk = 37  // flutter_local_notifications needs 37+
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true  // needed by flutter_local_notifications
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "pk.salemela.app"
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
    }

    // The permanent release key comes from GitHub secrets (see build-apk.yml).
    // Without them (e.g. a local build) the debug key is used instead.
    // Values are trimmed: a space or line break pasted into a secret is ignored.
    val keystoreFile = System.getenv("KEYSTORE_FILE")
    signingConfigs {
        if (keystoreFile != null && file(keystoreFile).exists()) {
            create("release") {
                storeFile = file(keystoreFile)
                storePassword = System.getenv("KEYSTORE_PASSWORD")?.trim()
                keyAlias = System.getenv("KEY_ALIAS")?.trim()
                keyPassword = System.getenv("KEY_PASSWORD")?.trim()
            }
        }
    }

    // The APK from our own download page updates itself (Updater.kt). The Play
    // bundle must not, so this is only on when the build asks for it.
    if (System.getenv("SELF_UPDATE") == "true") {
        sourceSets.getByName("release").manifest.srcFile("src/selfupdate/AndroidManifest.xml")
        defaultConfig.manifestPlaceholders["updateUrl"] = System.getenv("UPDATE_URL")
            ?: "https://github.com/masabomair/pkdeals/releases/latest/download/update.json"
        // plain http only for the update test, which runs its own small server
        defaultConfig.manifestPlaceholders["updateCleartext"] =
            (System.getenv("UPDATE_URL") ?: "").startsWith("http:").toString()
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    implementation("androidx.work:work-runtime:2.11.2")  // Updater.kt; same version as the workmanager plugin
}
