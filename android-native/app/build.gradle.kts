import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import groovy.json.JsonSlurper

// —— 版本号：与 iOS 端同号同规则（内部构建 = 下一个大版本线 + 杠几）——
// 唯一真源是 iOS 仓的 native-ios/version-state.json + native-mac/project.yml，
// 由 scripts/build-apk.sh 同步进本目录 version.json；也可用 -PaccBuild/-PaccName 直接覆盖。
val accVer: Map<*, *> = rootProject.file("version.json").takeIf { it.exists() }
    ?.let { runCatching { JsonSlurper().parseText(it.readText()) as Map<*, *> }.getOrNull() }
    ?: emptyMap<Any, Any>()
val accBuildNum = (project.findProperty("accBuild") as String?)?.toIntOrNull()
    ?: (accVer["build"] as? Number)?.toInt() ?: 2709
val accBuildName = (project.findProperty("accName") as String?) ?: (accVer["name"] as? String) ?: "29-4"
val accMarketing = (accVer["version"] as? String) ?: "1.0.0"

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.acc.tb"
    compileSdk = 37
    compileSdkMinor = 2

    defaultConfig {
        applicationId = "com.acc.tb"
        minSdk = 28
        targetSdk = 37
        // 与 iOS 同号同规则：构建号来源唯一 → version.json（由 scripts/build-apk.sh 从 iOS 的 version.sh 结果同步）
        versionCode = accBuildNum
        versionName = accMarketing
        buildConfigField("String", "ACCBUILD_NAME", "\"$accBuildName\"")
        buildConfigField("String", "SITE_BASE", "\"https://acc.240513.xyz\"")
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
        debug {
            isMinifyEnabled = false
        }
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    packaging {
        resources.excludes += setOf("/META-INF/{AL2.0,LGPL2.1}")
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-core")
    implementation("androidx.activity:activity-compose:1.13.1")
    debugImplementation("androidx.compose.ui:ui-tooling")
}

// 对拍用：把 chk 引擎当成 JVM 命令行跑（不需要模拟器/设备）
tasks.register<JavaExec>("chkCli") {
    group = "verification"
    description = "跑 ChkEngine：gradle :app:chkCli -Pxlsx=/path/to/附表.xlsx"
    dependsOn("compileDebugKotlin")
    classpath = files(layout.buildDirectory.dir("intermediates/built_in_kotlinc/debug/compileDebugKotlin/classes")) +
        configurations.getByName("debugRuntimeClasspath")
    mainClass.set("com.acc.tb.chk.ChkCli")
    args = listOfNotNull(project.findProperty("xlsx") as? String).ifEmpty { listOf("") }
}

// 报告对拍用：生成报告 docx 并解出 document.xml
// gradle :app:repCli -Pxlsx=/path/to/附表.xlsx -Pout=/tmp/rep-kotlin
tasks.register<JavaExec>("repCli") {
    group = "verification"
    description = "跑报告生成：gradle :app:repCli -Pxlsx=/path/to/附表.xlsx -Pout=/tmp/rep-kotlin"
    dependsOn("compileDebugKotlin")
    classpath = files(layout.buildDirectory.dir("intermediates/built_in_kotlinc/debug/compileDebugKotlin/classes")) +
        configurations.getByName("debugRuntimeClasspath")
    mainClass.set("com.acc.tb.rep.RepCli")
    args = listOf(
        (project.findProperty("xlsx") as? String) ?: "",
        (project.findProperty("out") as? String) ?: "/tmp/rep-kotlin",
    )
}
