// Built-in Kotlin (AGP 9): no kotlin-android plugin. The classpath line picks Kotlin 2.5.0 instead of AGP's default.
buildscript {
    dependencies { classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:2.5.0") }
}
plugins {
    id("com.android.application") version "9.5.3" apply false
    id("org.jetbrains.kotlin.plugin.compose") version "2.5.0" apply false
}
