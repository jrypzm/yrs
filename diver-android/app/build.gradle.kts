plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

// no libraries at all: a small app that opens at once
android {
    namespace = "com.yrs.diver"
    compileSdk = 36
    defaultConfig {
        applicationId = "com.yrs.diver"
        minSdk = 29
        targetSdk = 36
        versionCode = 2
        versionName = "1.1"
        resourceConfigurations += "en"
    }
    signingConfigs {
        create("release") {
            storeFile = file("../../music/app/years-release.jks")
            storePassword = "years-sideload"
            keyAlias = "years"
            keyPassword = "years-sideload"
        }
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = signingConfigs.getByName("release")
        }
        // the same small fast app, with the tests' switches in it
        create("look") { initWith(getByName("release")); matchingFallbacks += "release"; applicationIdSuffix = ".look" }
    }
    sourceSets { getByName("look") { java.srcDir("src/debug/java"); assets.srcDir("src/debug/assets") }; getByName("release").java.srcDir("src/quiet/java") }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    kotlinOptions { jvmTarget = "17"; freeCompilerArgs += listOf("-Xno-param-assertions", "-Xno-call-assertions", "-Xno-receiver-assertions") }
    buildFeatures { buildConfig = false }
    lint { checkReleaseBuilds = false }
    dependenciesInfo { includeInApk = false; includeInBundle = false }
    packaging { resources { excludes += listOf("kotlin/**", "META-INF/*.kotlin_module", "META-INF/*.version", "DebugProbesKt.bin", "kotlin-tooling-metadata.json") } }
    testOptions { unitTests.all { it.systemProperty("samples", System.getProperty("samples") ?: "/tmp/fl/samples"); it.testLogging.showStandardStreams = true; it.systemProperty("robolectric.dependency.repo.url", "https://maven-central.storage-download.googleapis.com/maven2"); it.systemProperty("robolectric.dependency.repo.id", "mirror"); it.systemProperty("net", System.getProperty("net") ?: ""); it.maxHeapSize = "2g"; it.outputs.upToDateWhen { false } }; unitTests.isIncludeAndroidResources = true }
}
dependencies { testImplementation("junit:junit:4.13.2"); testImplementation("org.robolectric:robolectric:4.14.1") }
