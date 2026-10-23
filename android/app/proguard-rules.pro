# Flutter embedding classes are instantiated reflectively by the Android runtime
# (manifest components, generated plugin registrants), so R8 must keep them.
-keep class io.flutter.** { *; }
-keepattributes *Annotation*, Signature, InnerClasses, EnclosingMethod, SourceFile, LineNumberTable

# The launcher activity is referenced by name from AndroidManifest.xml.
-keep class com.chatterboxai.app.MainActivity { *; }

# The Flutter embedding references Play Core (deferred components / split install),
# which this app does not depend on. Without this, R8 fails the release build with
# "Missing class com.google.android.play.core.*".
-dontwarn com.google.android.play.core.**

# http and dio are pure Dart packages: no JVM classes, so no keep rules are needed.
# flutter_riverpod is pure Dart as well.

# Pigeon-generated plugin APIs (shared_preferences, secure_storage, ...) are
# invoked by name from the Dart side. On a real device R8 renamed their members
# and the app died at startup with NoSuchMethodError on
# SharedPreferencesApiRegistrar.getAll.
-keep class io.flutter.plugins.** { *; }
-keepclassmembers class io.flutter.plugins.** { *; }

# flutter_local_notifications instantiates these receivers from AlarmManager.
-keep class com.dexterous.** { *; }

# Kotlin suspend functions in Pigeon APIs break under R8 full-mode optimization.
-dontoptimize