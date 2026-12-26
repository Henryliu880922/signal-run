# 保留行號，當機紀錄還原後才看得出是哪一行
-keepattributes SourceFile,LineNumberTable

# 以下是 Godot 4.8 官方的規則（platform/android/java/app/proguard-rules.pro）。
# 引擎會從原生程式用名稱找這些類別和方法，不能改名或刪掉
-keep class com.godot.** { *; }
-keep class org.godotengine.** { *; }
-keep class ** extends org.godotengine.godot.plugin.GodotPlugin { *; }
-keepattributes *Annotation*
-keepclassmembers class * {
    @org.godotengine.godot.plugin.UsedByGodot *;
}
-keepclasseswithmembernames class * {
    native <methods>;
}
-keep public class * extends android.app.Activity
-keep public class * extends android.app.Application
-keep public class * extends android.app.Service
