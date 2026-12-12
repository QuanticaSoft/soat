# The ML Kit text recognition plugin references every script's options class,
# but the app only bundles the Latin model.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# ML Kit discovers its component registrars by reflection; without these
# rules R8 strips them in release and text recognition fails with a
# NullPointerException when processing an image.
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_** { *; }
