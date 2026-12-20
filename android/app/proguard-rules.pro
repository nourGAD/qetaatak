# google_mobile_ads pulls in WorkManager, which creates WorkDatabase_Impl
# by reflection; R8 strips its constructor in release builds and the app
# crashes on launch (Unable to get provider InitializationProvider).
-keep class androidx.work.impl.WorkDatabase_Impl { <init>(); }
