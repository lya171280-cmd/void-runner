# Island Hopper 3D — v1.2.1 (إصدار الإضافات + إصلاحات لعب)

## ملخص

هذا الإصدار يضيف أربع إضافات Godot حقيقية مستخدمة داخل اللعبة (لا توثيقًا فقط)،
ويصلح أخطاء لعب حقيقية كشفها سلطعون آلي يقود نفسه بشجرة سلوك Beehave.

## الملف

| | |
|---|---|
| الملف | `build/android/IslandHopper3D.apk` |
| الحجم | 65,761,666 بايت (62.7 ميجابايت) |
| SHA-256 | `a30a1fba06c945dcba097907f078184a3df41898be9904e031c7001b888fd9ca` |
| الحزمة | `com.arena.islandhopper3d` |
| الإصدار | versionCode **4** / versionName **1.2.1** |
| التواقيع | موقّع (release keystore، alias `voidrunner`) |
| المعماريات | arm64-v8a + armeabi-v7a |
| minSdk / targetSdk | 24 / 36 |

## الإضافات

| الإضافة | الإصدار | أين تُستخدم |
|---|---|---|
| Phantom Camera | `v0.12.1.1` | `scripts/gameplay/chase_camera.gd` — `PhantomCamera3D` + `PhantomCameraHost` مع بديل `SpringArm3D` |
| Beehave | `v2.9.3` | `scripts/gameplay/behaviour/*` — شجرة سلوك السلطعون الآلي (نجاة / جمع / هدف) |
| Dialogue Manager | `v4.2.0` | `dialogue/hints.dialogue` + `scripts/ui/hint_director.gd` + لوحة إرشاد في الـ HUD |
| GUT | `v9.7.1` | `tests/unit/*` — 18 اختبار / 98 تحقّق |

## أخطاء أُصلحت

1. **الأصداف كانت غير قابلة للالتقاط من الأرض**: كانت تطفو 1.2 م ونصف قطر الالتقاط
   1.15 م، ومقياس «الوصول» في منطق البوت كان مسافة ثلاثية الأبعاد ⇒ استحالة الجمع
   في بعض الحالات. الآن الارتفاع 0.85 م ونصف القطر 1.9 م والمقياس أفقي.
2. **شجرة السلوك كانت تتوقف بعد أول سقوط في الماء**: فرع النجاة كان يُرجع `SUCCESS`
   فينهي الـ Selector الدوران. الآن يُرجع `FAILURE` كخطوة استرداد.
3. **انفجار الجزيئات كان يفشل بالكامل** عند إعادة استخدام عقدة محرَّرة
   (إسناد مُصنَّف على `Nil` في `_particles`).
4. أخطاء تشغيل من الإضافتين: تسجيل `BeehaveGlobalDebugger` و`PhantomCameraManager`
   كـ autoload، وبناء ريج الكاميرا بعد دخول المشهد، وتثبيت `camera_3d` للـ host.

## نتائج التحقق

- `--headless --import`: بلا أخطاء سكربت.
- GUT: `18 tests / 98 asserts` ناجحة.
- `-- --playtest`: السلطعون الآلي ينهي المرحلة 1 بـ **7/7 أصداف** في ~6.5 ثانية محاكاة،
  ثم المرحلة 2 تُحمَّل (9 أصداف) وإعادة الإحياء بعد الماء تعمل.
- `-- --perf`: `draw_calls=172, objects=407`.

## إصلاحات 1.2.1 (بعد اختبار لعب)

| المشكلة | الإصلاح |
|---|---|
| الإحياء بعد السقوط كان يختار أقرب جزيرة إلى **نقطة السقوط**، فيرميك للأمام على جزيرة لم تصلها بعد | الإحياء يعيدك إلى الجزيرة التي **سقطت منها** (`nearest_island(_last_safe)`) |
| نصف قطر التقاط الصدفة ١.٩ م حول نقطة أعلى الرمل: التقاط من بعيد وعبر الصناديق | كرة ١.١٥ م متمركزة على الصدفة (٠.٩ م) — التقاط باللمس |
| الصدفة صغيرة وباهتة على الرمل الفاتح | أكبر ~٢٠٪ + توهّج أقوى + قرص أوسع |
| بطاقات القائمة/النتيجة قد تُقصّ على الهواتف القصيرة فيخرج زر المتابعة خارج الشاشة | محتوى البطاقات داخل `ScrollContainer` يُقاس على المحتوى ويُحدّ بـ٨٠٪ من الشاشة |
| لوحة الإرشاد تبقى ظاهرة فوق بطاقة الإيقاف/الإعدادات | تُخفى عند `set_playing(false)` |
| لا صوت للفوز/العدّ التنازلي | نغمات مولّدة برمجيًا: `win`, `tick`, `gasp` (PCM 16-bit، بلا أصول جديدة) |

## التحميل

`https://github.com/lya171280-cmd/void-runner/releases/download/v3d-island-1.2.0/IslandHopper3D.apk`

## أوامر إعادة البناء

```bash
GODOT=/home/user/tools_godot/Godot_v4.8-stable_linux.x86_64
$GODOT --headless --path . --export-release "Android" build/android/IslandHopper3D.apk
XDG_DATA_HOME=/home/user/xdg/data XDG_CONFIG_HOME=/home/user/xdg/config \
  $GODOT --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -ginclude_subdirs -gexit
```
