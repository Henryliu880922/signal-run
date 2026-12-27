plugins {
    id("com.android.application")
}

// Signing data lives in keystore.properties (never shared or committed).
// Read line by line so that a password may contain any character.
val signingFile = rootProject.file("keystore.properties")
val signingValues: Map<String, String> =
    if (signingFile.exists()) {
        signingFile.readLines()
            .filter { "=" in it && !it.trimStart().startsWith("#") }
            .associate { it.substringBefore("=").trim() to it.substringAfter("=").trim() }
    } else {
        emptyMap()
    }
val hasSigning = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
    .all { !signingValues[it].isNullOrEmpty() }

android {
    namespace = "com.godot.game"
    compileSdk = 36

    defaultConfig {
        // Provisional id: settle it before the first store release, it cannot change afterwards.
        applicationId = "com.signalrun.game"
        minSdk = 24
        targetSdk = 36
        versionCode = 7
        versionName = "0.0.1-PreRelease"

        ndk {
            abiFilters += listOf("armeabi-v7a", "arm64-v8a")
        }
    }

    if (hasSigning) {
        signingConfigs {
            create("signalRun") {
                storeFile = file(signingValues.getValue("storeFile"))
                storePassword = signingValues.getValue("storePassword")
                keyAlias = signingValues.getValue("keyAlias")
                keyPassword = signingValues.getValue("keyPassword")
            }
        }
        // One signature for both, so a test install can be updated by a release build.
        buildTypes {
            getByName("debug") { signingConfig = signingConfigs.getByName("signalRun") }
            getByName("release") { signingConfig = signingConfigs.getByName("signalRun") }
        }
    }

    buildTypes {
        release {
            // Run the release build on the phone too, so R8 is tested before the store sees it.
            isDefault = true
            isMinifyEnabled = true
            // Godot looks some resources up by name, and its own template keeps this off.
            isShrinkResources = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    androidResources {
        // The exported game keeps files in ".godot" and "_cl_", which Android skips by default.
        ignoreAssetsPattern = "!.svn:!.git:!.gitignore:!.ds_store:!*.scc:!CVS:!thumbs.db:!picasa.ini:!*~"
    }

    packaging {
        jniLibs {
            // Godot needs compressed native libraries on Android 10 and older.
            useLegacyPackaging = true
            // Godot ships these already stripped, so package them as they are without a warning.
            keepDebugSymbols += listOf("**/libgodot_android.so", "**/libc++_shared.so")
        }
    }
}

dependencies {
    // Must match the Godot version that exported app/src/main/assets.
    implementation("org.godotengine:godot:4.8.0.stable")
    implementation("androidx.fragment:fragment:1.8.6")
    implementation("androidx.core:core-splashscreen:1.0.1")
    implementation("androidx.documentfile:documentfile:1.1.0")
}
