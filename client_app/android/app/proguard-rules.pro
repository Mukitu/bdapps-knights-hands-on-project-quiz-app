# R8 / ProGuard rules for Quiz App BD — release build.
#
# Most of the work is done by `proguard-android-optimize.txt`, which is
# already included from `build.gradle.kts`. This file only contains the
# project-specific `-keep` rules for libraries that use reflection
# (Firebase, Flutter, Hive, google_sign_in, etc.) and would otherwise be
# stripped or renamed by R8.

# ── Flutter / Dart ────────────────────────────────────────────────────────
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# ── Firebase / Firebase Messaging ─────────────────────────────────────────
-keep class com.google.firebase.** { *; }
-keep class com.google.firebase.messaging.** { *; }
-dontwarn com.google.firebase.**

# ── Play Services ─────────────────────────────────────────────────────────
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**

# ── google_sign_in ────────────────────────────────────────────────────────
-keep class com.google.android.gms.auth.** { *; }
-keep class com.google.api.client.** { *; }
-dontwarn com.google.api.client.**

# ── Hive (uses generated adapters) ────────────────────────────────────────
-keep class * extends androidx.room.RoomDatabase
-keep @androidx.room.Entity class *
-keepclassmembers class * {
    @androidx.room.* <methods>;
}

# ── Kotlin / coroutines ───────────────────────────────────────────────────
-keepclassmembers class kotlinx.coroutines.** { volatile <fields>; }
-dontwarn kotlinx.coroutines.**

# ── Native crash reporters / NDK ───────────────────────────────────────────
# Keep any class that declares native methods along with the method names
# themselves, so JNI lookups still resolve after R8 obfuscation.
-keepclasseswithmembernames class * {
    native <methods>;
}

# ── Suppress R8 warnings for missing optional deps ────────────────────────
-dontwarn javax.annotation.**
-dontwarn javax.inject.**
-dontwarn org.checkerframework.**
-dontwarn org.codehaus.mojo.animal_sniffer.IgnoreJRERequirement

# ── Play Core (deferred components / split-install) ───────────────────────
# Flutter's `FlutterPlayStoreSplitApplication` references Play Core classes
# for deferred-components support. We don't use that feature, but R8 still
# needs to know the references are intentional rather than missing. These
# are the standard Flutter-team-shipped rules.
-dontwarn com.google.android.play.core.**
-keep class com.google.android.play.core.** { *; }