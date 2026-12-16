import java.util.Base64
import java.net.URI
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseSigning = rootProject.file("key.properties")
val requireReleaseSigning = providers.gradleProperty("atlantikoRequireReleaseSigning").orNull == "true"
val releaseKeys = Properties().apply {
    if (releaseSigning.isFile) releaseSigning.inputStream().use { load(it) }
}
fun releaseKey(name: String): String =
    releaseKeys.getProperty(name)?.takeIf { it.isNotBlank() }
        ?: error("Missing $name in android/key.properties")

android {
    namespace = "com.atlantiko.atlantiko"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.atlantiko.atlantiko"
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

    if (releaseSigning.isFile) {
        signingConfigs.create("atlantikoRelease") {
            storeFile = rootProject.file(releaseKey("storeFile"))
            require(storeFile?.isFile == true) { "Android release keystore file is missing" }
            storePassword = releaseKey("storePassword")
            keyAlias = releaseKey("keyAlias")
            keyPassword = releaseKey("keyPassword")
        }
    }
    buildTypes {
        release {
            require(!requireReleaseSigning || releaseSigning.isFile) {
                "Customer release requires android/key.properties"
            }
            signingConfig = signingConfigs.findByName("atlantikoRelease")
                ?: signingConfigs.getByName("debug")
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

// Validate before Flutter compilation, including plain `flutter build apk`.
val validateBackendConfiguration = tasks.register("validateBackendConfiguration") {
    doLast {
        val defines = (project.findProperty("dart-defines") as? String).orEmpty()
            .split(',').filter { it.isNotBlank() }.associate {
                val decoded = String(Base64.getDecoder().decode(it), Charsets.UTF_8)
                val parts = decoded.split('=', limit = 2)
                parts[0] to parts.getOrElse(1) { "" }
            }
        val environment = defines["APP_ENV"] ?: "development"
        require(environment in listOf("development", "staging", "production")) { "Invalid APP_ENV" }
        val demo = defines["DEMO_MODE"] == "true"
        require(!demo || environment == "development") { "Demo is development-only" }
        val url = defines["SUPABASE_URL"].orEmpty()
        val key = defines["SUPABASE_PUBLISHABLE_KEY"].orEmpty()
        if (!demo) {
            val uri = runCatching { URI(url) }.getOrNull()
            require(uri?.scheme == "https" && !uri.host.isNullOrEmpty() && uri.userInfo == null && uri.query == null && uri.fragment == null && Regex("^sb_publishable_[A-Za-z0-9_-]+$").matches(key)) {
                "Missing/invalid public backend configuration: supply both URL and publishable key."
            }
        }
    }
}
tasks.configureEach {
    if (name.startsWith("compileFlutterBuild") || name == "preBuild") {
        dependsOn(validateBackendConfiguration)
    }
}
