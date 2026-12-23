# google_mobile_ads pulls in WorkManager, which creates WorkDatabase_Impl by reflection;
# R8 strips it in release builds and the app crashes on launch
# (Unable to get provider InitializationProvider: Failed to create an instance of WorkDatabase).
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.** { *; }
-dontwarn androidx.work.**

# In-app voice calls
-keep class org.webrtc.** { *; }
-keep class com.cloudwebrtc.webrtc.** { *; }
-keep class com.hiennv.flutter_callkit_incoming.** { *; }
-dontwarn org.webrtc.**
