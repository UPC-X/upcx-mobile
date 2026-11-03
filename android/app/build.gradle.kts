plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingValues = listOf("UPCX_KEYSTORE_PATH", "UPCX_KEYSTORE_PASSWORD", "UPCX_KEY_ALIAS", "UPCX_KEY_PASSWORD")
    .associateWith { System.getenv(it)?.takeIf(String::isNotBlank) }
val hasReleaseSigning = signingValues.values.all { it != null }

gradle.taskGraph.whenReady {
    if (allTasks.any { it.project == project && it.name.contains("Release", ignoreCase = true) } && !hasReleaseSigning) {
        throw GradleException("UPC-X release signing requires UPCX_KEYSTORE_PATH, UPCX_KEYSTORE_PASSWORD, UPCX_KEY_ALIAS and UPCX_KEY_PASSWORD. Use a debug QA build for local review.")
    }
}

android {
    namespace = "pe.edu.upc.upcx_mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "pe.edu.upc.upcx_mobile"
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

    flavorDimensions += "environment"
    productFlavors {
        create("perf") {
            dimension = "environment"
            applicationIdSuffix = ".perf"
            versionNameSuffix = "-perf"
            manifestPlaceholders["appLabel"] = "UPC-X Perf"
        }
        create("qa") {
            dimension = "environment"
            applicationIdSuffix = ".qa"
            versionNameSuffix = "-qa"
            manifestPlaceholders["appLabel"] = "UPC-X QA"
        }
        create("prod") {
            dimension = "environment"
            manifestPlaceholders["appLabel"] = "UPC-X"
        }
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("upcxRelease") {
                storeFile = file(signingValues.getValue("UPCX_KEYSTORE_PATH")!!)
                storePassword = signingValues.getValue("UPCX_KEYSTORE_PASSWORD")
                keyAlias = signingValues.getValue("UPCX_KEY_ALIAS")
                keyPassword = signingValues.getValue("UPCX_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            if (hasReleaseSigning) {
                signingConfig = signingConfigs.getByName("upcxRelease")
            }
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
