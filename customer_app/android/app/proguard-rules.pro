# Flutter
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.embedding.** { *; }

# Google Maps
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**

# Play Core (deferred components)
# Flutter's embedding references Play Core for deferred components, but this app does not
# depend on it. R8 in AGP 8+ treats missing classes as errors instead of warnings, so the
# release build fails without these rules (they are the contents of the generated
# build/app/outputs/mapping/release/missing_rules.txt).
-dontwarn com.google.android.play.core.**

# JSON serialization (freezed/json_serializable)
-keep class com.example.owjek.** { *; }

# General Android
-keepattributes *Annotation*
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
