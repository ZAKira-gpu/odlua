# Flutter
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**
# Flutter deferred components reference Play Core (not used)
-dontwarn com.google.android.play.core.**

# Firebase / Google Play services
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**

# Local notifications (uses Gson reflection for scheduled notifications)
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keepattributes Signature
-keepattributes *Annotation*

# Video player (ExoPlayer / Media3)
-keep class androidx.media3.** { *; }
-dontwarn androidx.media3.**

# Keep line numbers for crash reports
-keepattributes SourceFile,LineNumberTable
