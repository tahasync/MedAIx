allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

// Compile plugin Android modules against the app's selected SDK. Some plugins
// inherit Flutter's default compileSdk (36), which is too low for dependencies
// that now require API 37. Namespace and NDK settings remain owned by each
// plugin.
subprojects {
    if (name == "app") {
        return@subprojects
    }
    afterEvaluate {
        val appAndroid = rootProject.project(":app").extensions.findByName("android")
            ?: return@afterEvaluate
        val appCompileSdk = appAndroid.javaClass.methods
            .firstOrNull { it.name == "getCompileSdk" && it.parameterCount == 0 }
            ?.invoke(appAndroid) as? Int
            ?: return@afterEvaluate
        val androidExt = extensions.findByName("android") ?: return@afterEvaluate
        androidExt.javaClass.methods
            .firstOrNull { it.name == "setCompileSdk" && it.parameterCount == 1 }
            ?.invoke(androidExt, appCompileSdk)
        val appNdkVersion = appAndroid.javaClass.methods
            .firstOrNull { it.name == "getNdkVersion" && it.parameterCount == 0 }
            ?.invoke(appAndroid) as? String
            ?: return@afterEvaluate
        androidExt.javaClass.methods
            .firstOrNull { it.name == "setNdkVersion" && it.parameterCount == 1 }
            ?.invoke(androidExt, appNdkVersion)
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
