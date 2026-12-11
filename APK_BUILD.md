# بناء ملف APK — Void Runner

الملف الجاهز (موقَّع ومختبر): `builds/android/VoidRunner-release.apk` (~60 MB)

| البند | القيمة |
|---|---|
| معرّف التطبيق | `com.arena.voidrunner` |
| الإصدار | 1.0 (versionCode 1) |
| أقل نسخة أندرويد | 7.0 (API 24) |
| المعماريات | arm64-v8a + armeabi-v7a (بدون x86) |
| الاتجاه | أفقي مقفل (landscape) |
| العرض | immersive fullscreen + vibrate |
| التوقيع | مفتاح الإصدار `release.keystore` (alias: voidrunner) |

## إعادة البناء من الصفر

```bash
export ANDROID_HOME=/home/user/android_sdk
export XDG_CONFIG_HOME=/home/user/xdg/config      # بسبب مشكلة صلاحيات ~/.config
G=/home/user/tools_godot/Godot_v4.8-stable_linux.x86_64

# 1) استيراد الأصول (مرة واحدة أو بعد أي تعديل)
$G --headless --import --path .

# 2) تصدير APK (نسخة release موقّعة)
$G --headless --path . --export-release "Android" builds/android/VoidRunner-release.apk
```

إعدادات التصدير محفوظة في `export_presets.cfg` (preset باسم **Android**) ومسارات
SDK/JDK/mفتاح التوقيع محفوظة في `~/.config/godot/editor_settings-4.8.tres`
(أو مجلد `XDG_CONFIG_HOME` البديل).

## التثبيت على الهاتف

```bash
adb install -r builds/android/VoidRunner-release.apk
```
أو انسخ الملف إلى الهاتف وثبّته يدويًا (اسمح بـ «تثبيت من مصادر غير معروفة»).
