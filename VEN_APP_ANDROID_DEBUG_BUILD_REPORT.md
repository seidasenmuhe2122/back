# VEN APP Android Debug Build Report

**Date:** 2026-11-02  
**Package:** `com.venapp.app`  
**Result:** **Debug APK built and verified**

## Build configuration inspected

- Flutter 3.47.9 / Dart 3.13.7.
- Android Gradle Plugin 9.1.0; Gradle wrapper 9.3.1; Kotlin plugin 2.4.0.
- Android `compileSdk` / `targetSdk`: 36; `minSdk`: 24.
- Java source/target and Kotlin bytecode target: 17.
- Active Java: Microsoft OpenJDK 17.0.21.0.2 (`JAVA_HOME=C:\Program Files\Microsoft\jdk-17.0.21.21-hotspot\`); Java 27 remains installed.
- Wrapper URL: `https://services.gradle.org/distributions/gradle-9.3.1-all.zip`.
- Official compatibility: AGP 9.1.0 specifies Gradle 9.3.1, Build Tools 36.0.0, and JDK 17. Gradle 9.3.1 supports running on Java 17–25.
- References: [AGP 9.1.0 release notes](https://developer.android.com/build/releases/agp-9-1-0-release-notes); [Gradle 9.3.1 Java compatibility](https://docs.gradle.org/9.3.1/userguide/compatibility.html).
- Google Maven repository is configured with `google()`; Maven Central and Gradle Plugin Portal are also configured.
- The manifest application label is `VEN APP`; requested ID and namespace are `com.venapp.app`.
- Android permissions present: `INTERNET`, `ACCESS_NETWORK_STATE`, and `POST_NOTIFICATIONS`.
- Both root and Android `google-services.json` identify project `ven-app-eefd2` and package `com.venapp.app`; their contents match.
- Build Types release configuration requires an owner-provided signing key and non-sample AdMob App ID. No release credentials were created or accessed.

## Local prerequisite status

| Requirement | Status |
|---|---|
| Supported Gradle JVM | Ready: Microsoft OpenJDK 17.0.21.0.2; verified by `java -version`, `javac -version`, and Gradle runtime |
| Android Build Tools 36.0.0 | Installed and verified |
| Android platform API 36 | Installed; `platforms\android-36\android.jar` exists |
| Platform Tools | 37.0.1 installed |
| Android emulator/device | None connected; not required for APK assembly |
| Gradle distribution | Official Gradle 9.3.1 distribution downloaded and wrapper verified |
| Maven Central dependencies | Resolved through normal Gradle dependency resolution; prior DNS failures were intermittent |
| NDK | 28.2.13676358 installed automatically by AGP for the project configuration |
| Additional Android platform | API 34 installed automatically during Gradle build |

## Dependency diagnosis and build output

The prior failed downloads were:

- `org.jetbrains.kotlin:kotlin-reflect:2.2.21` from `https://repo.maven.apache.org/maven2/org/jetbrains/kotlin/kotlin-reflect/2.2.21/kotlin-reflect-2.2.21.jar`
- `org.jetbrains.kotlin:kotlin-gradle-plugin:2.0.0` (`kotlin-gradle-plugin-2.0.0-gradle85.jar`) from `https://repo.maven.apache.org/maven2/org/jetbrains/kotlin/kotlin-gradle-plugin/2.0.0/kotlin-gradle-plugin-2.0.0-gradle85.jar`
- `org.jetbrains.kotlin:kotlin-compiler-embeddable:2.2.21` from `https://repo.maven.apache.org/maven2/org/jetbrains/kotlin/kotlin-compiler-embeddable/2.2.21/kotlin-compiler-embeddable-2.2.21.jar`

Gradle's prior error was `No such host is known (repo.maven.apache.org)`: intermittent DNS/name resolution, not TLS/certificates or an HTTP error. Maven Central and Google Maven are correctly configured in project settings; the Gradle Plugin Portal is also configured for plugins. There are no proxy environment variables or Gradle user init scripts. Google Maven `Resource missing` log entries are expected when an artifact is not hosted there; Gradle falls through to Maven Central. No repository declarations or versions were changed.

Safe `curl.exe --silent --show-error --location --head --max-time 30 --retry 1 --retry-delay 2 --write-out ...` probes to the exact Maven Central compiler JAR, Google Maven AGP 9.1.0 POM, and official Flutter Google Storage engine artifact each returned HTTP 200 with exit 0. There are no proxy environment variables, user Gradle properties, or user init scripts. Normal Gradle resolution then downloaded the previously missing Kotlin artifacts and other dependencies into the existing cache.

The successful diagnostic command was:

```powershell
Set-Location C:\ven-app\flutter_integration\android
.\gradlew.bat --stacktrace --info :app:assembleDebug
```

It exited 0 with `BUILD SUCCESSFUL in 1h 1m 14s`. Full `--info` output: `%TEMP%\ven-app-gradle-assembleDebug-info.log`.

The requested Flutter checks all passed: `flutter pub get` exit 0; `flutter test` exit 0 with 42 tests; targeted `flutter analyze` exit 0 with no issues.

The Flutter build command:

```powershell
Set-Location C:\ven-app\flutter_integration
flutter build apk --debug
```

exited 0 in 233.3 seconds. Verified artifact:

- Absolute path: `C:\ven-app\flutter_integration\build\app\outputs\flutter-apk\app-debug.apk`
- Size: 198,036,288 bytes
- SHA-256: `AB42F728C35B493CEEB63681B6B1089A31E41D84FF325DE733D4760A2EB63ADE`
- `apkanalyzer manifest application-id`: exit 0, `com.venapp.app`
- `apkanalyzer manifest print`: exit 0, `android:label="VEN APP"`
- `aapt dump badging`: exit 0; package and application label agree.

Release builds were not run because they require the absent owner-supplied keystore and production AdMob ID.

No repository sources, Gradle versions, Maven repositories, TLS settings, or system-wide Java settings were changed. Gradle downloaded dependencies only from configured official repositories; AGP installed the required NDK/API platform using official Android SDK packages. Flutter Auth pilot remains disabled in release builds (`defaultValue: false` and `!kReleaseMode`); Django remains the identity and authorization authority. No live Firebase/production data, deployment, or commit was involved.

## Remaining blockers

No Android debug-build blocker remains. Release signing and production `ADMOB_APP_ID` are intentionally unresolved and no release build was attempted. Flutter Doctor's missing Visual Studio warning applies only to Windows desktop development, not Android. Flutter also emitted a non-blocking notice that current plugins apply KGP; future Flutter versions may require those plugins to migrate to built-in Kotlin.

## Network endpoints

- Gradle wrapper: `https://services.gradle.org/distributions/gradle-9.3.1-all.zip`
- Google Maven: `https://dl.google.com/dl/android/maven2/` (Gradle `google()` repository)
- Android packages: official Android SDK repository via SDK Manager
- JDK: Microsoft official download listed in [Microsoft OpenJDK download documentation](https://learn.microsoft.com/en-us/java/openjdk/download)

No mirror or TLS bypass was used.
