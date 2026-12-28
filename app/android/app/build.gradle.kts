import java.util.Properties

plugins {
    id("com.android.application")
    // Flutter 插件必须在 Android 插件之后应用。
    id("dev.flutter.flutter-gradle-plugin")
}

// 由维护者在构建机上提供。缺少配置时保留未签名产物，不借用调试签名。
val signingPropertiesFile = rootProject.file("key.properties")
val releaseProperties = if (signingPropertiesFile.isFile) {
    Properties().apply {
        signingPropertiesFile.inputStream().bufferedReader(Charsets.UTF_8).use { load(it) }
    }
} else null

android {
    namespace = "com.puretransit.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.puretransit.app"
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

    signingConfigs {
        releaseProperties?.let { properties ->
            fun requiredValue(name: String): String = properties.getProperty(name)
                ?.takeIf { it.isNotBlank() } ?: error("key.properties 缺少有效的 $name")

            create("release") {
                storeFile = rootProject.file(requiredValue("storeFile"))
                storePassword = requiredValue("storePassword")
                keyAlias = requiredValue("keyAlias")
                keyPassword = requiredValue("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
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
