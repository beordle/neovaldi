plugins {
    id("com.android.application") version "9.2.1"
}

android {
    namespace = "com.lightvela.skyglass"
    compileSdk = 37
    defaultConfig {
        applicationId = "com.lightvela.skyglass"
        minSdk = 24
        targetSdk = 36
        versionCode = 1
        versionName = "1.0"
    }

    val preview = providers.gradleProperty("skyglassPreview").get()
    sourceSets.named("main") { assets.srcDir("$preview/assets") }
    packaging.resources.excludes += "META-INF/DEPENDENCIES"
}
dependencies {
    val preview = providers.gradleProperty("skyglassPreview").get()
    implementation(files("$preview/VelaValdi_android.aar"))
    implementation("javax.inject:javax.inject:1")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("androidx.dynamicanimation:dynamicanimation:1.0.0")
    implementation("androidx.lifecycle:lifecycle-process:2.8.3")
}
