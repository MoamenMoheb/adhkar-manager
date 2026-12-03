# Preserve generic signatures and annotations for Gson (used by flutter_local_notifications)
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class com.moamenmoheb.adhkar_sanctuary.** { *; }
