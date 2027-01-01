import java.util.Properties

plugins {
    id("com.android.application")
    // Flutter 插件必须在 Android 插件之后应用。
    id("dev.flutter.flutter-gradle-plugin")
}

// 由维护者在构建机上提供。缺少配置时保留未签名产物，不借用调试签名。
// 发布机可在构建进程内指定外部配置，避免将凭据复制到源码检出目录。
val externalSigningFile = providers.environmentVariable("PURETRANSIT_SIGNING_PROPERTIES")
    .orNull?.takeIf { it.isNotBlank() }
val signingPropertiesFile = rootProject.file(externalSigningFile ?: "key.properties")
if (externalSigningFile != null && !signingPropertiesFile.isFile) {
    error("指定的 Android 签名配置不可用")
}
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
        testInstrumentationRunner = "android.test.InstrumentationTestRunner"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // 公开版本名只含三段数字；Android 覆盖安装所需的整数码独立递增。
        versionCode = 6
        versionName = flutter.versionName
        // 单独指定 ARM64 时，第三方 AAR 也只保留该架构；不使用会改写版本码的分包方式。
        if (project.findProperty("target-platform") == "android-arm64" &&
            project.findProperty("split-per-abi") != "true") {
            ndk.abiFilters.clear()
            ndk.abiFilters.add("arm64-v8a")
        }
    }

    signingConfigs {
        releaseProperties?.let { properties ->
            fun requiredValue(name: String): String = properties.getProperty(name)
                ?.takeIf { it.isNotBlank() } ?: error("key.properties 缺少有效的 $name")

            create("release") {
                storeFile = signingPropertiesFile.parentFile.resolve(requiredValue("storeFile"))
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

dependencies {
    // 原生回归测试使用系统自带的测试框架，不随应用打包。
    val platform = "android-${flutter.compileSdkVersion}"
    androidTestCompileOnly(files(androidComponents.sdkComponents.sdkDirectory.map {
        it.file("platforms/$platform/optional/android.test.base.jar")
    }))
}

flutter {
    source = "../.."
}
