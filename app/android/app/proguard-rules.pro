# R8 keeps what Flutter and the method channels reach by name. The mapping file goes to releases/<version>/ for
# symbolicating crash frames (24.7).
-keep class in.rankwise.practice.** { *; }
-keepattributes SourceFile,LineNumberTable
# 15: WebRTC is reached from JNI by name.
-keep class org.webrtc.** { *; }
-keep class com.cloudwebrtc.webrtc.** { *; }
