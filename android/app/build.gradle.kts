import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 发布签名。这里只有“读取逻辑”，密钥本身永远不进仓库：
// - 本地：在 android/ 下放 key.properties 和密钥文件（两者都已在 android/.gitignore 里）；
// - CI：工作流用仓库 Secrets 现场生成这两个文件。
// 两者都没有时退回 debug 签名，flutter build apk --release 依旧能直接装到手机上试用。
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.changyo.app_locker"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.changyo.app_locker"
        // AppLocker 只支持 Android 15（API 35）及以上。
        minSdk = 35
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // 匿名使用统计上报的站点地址；调试包可以在本机联调。
        buildConfigField("String", "SITE_BASE_URL", "\"https://applocker.changyo.me\"")
    }

    buildFeatures {
        buildConfig = true
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                val storeFilePath = keystoreProperties.getProperty("storeFile")
                    ?: error("android/key.properties 里缺少 storeFile")
                storeFile = rootProject.file(storeFilePath)
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            // 调试包默认连本机 Worker（adb reverse tcp:8793 tcp:8793），统计失败不影响任何功能。
            buildConfigField("String", "SITE_BASE_URL", "\"http://127.0.0.1:8793\"")
        }
        release {
            signingConfig = signingConfigs.getByName(if (hasReleaseKeystore) "release" else "debug")
            buildConfigField("String", "SITE_BASE_URL", "\"https://applocker.changyo.me\"")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // LockRule 的时间计算单元测试跑在 JVM 上，需要一份可用的 org.json 实现。
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
}

flutter {
    source = "../.."
}
