# R8 keeps what Flutter and the method channels reach by name. The mapping file goes to releases/<version>/ for
# symbolicating crash frames (24.7).
-keep class in.rankwise.practice.** { *; }
-keepattributes SourceFile,LineNumberTable
# 15: WebRTC is reached from JNI by name.
-keep class org.webrtc.** { *; }
-keep class com.cloudwebrtc.webrtc.** { *; }
# WorkManager (the desk card's 15-minute check) opens its Room database by reflection on WorkDatabase_Impl's
# no-argument constructor, and makes its own workers by reflection too. Build 58 shipped with that constructor
# stripped, so the app closed on every launch (WorkManager starts with the app). Keep them.
-keep class * extends androidx.room.RoomDatabase { <init>(...); }
-keep class androidx.work.** { *; }
-keep class * extends androidx.work.ListenableWorker { <init>(android.content.Context, androidx.work.WorkerParameters); }
