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

# 以下和 PhotoAlbum 相同：保留無邊框官方元件的名稱和參數型別。
# 名稱被改掉的話，Play Console 認不出來，會顯示「可能不會向所有使用者顯示無邊框畫面」
-keep class androidx.activity.EdgeToEdge { *; }
-keepnames class androidx.activity.EdgeToEdge** { *; }
-keepnames class androidx.activity.SystemBarStyle** { *; }
-keepnames class androidx.activity.ComponentActivity

# 官方元件會替舊手機設定狀態列和導覽列的顏色，這兩個方法在 Android 15 已淘汰。
# 遊戲全螢幕，這兩列平常是隱藏的，不需要設定顏色，所以打包時直接拿掉
-assumenosideeffects class android.view.Window {
    public void setStatusBarColor(int);
    public void setNavigationBarColor(int);
}
