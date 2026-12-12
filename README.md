<div dir="rtl">

# 🚀 هارب الفراغ — VOID RUNNER

لعبة أركيد فضائية **سريعة وبسيطة** مبنية بمحرك **Godot 4.8** (GL Compatibility) بواجهة عربية كاملة
وبكل أصول **Kenney** المجانية (CC0) — رسومات وأصوات وخطوط.

![menu](docs/shot_menu.png)
![gameplay](docs/shot_game.png)
![boss](docs/shot_boss.png)

## 🔗 روابط جاهزة

| ماذا | الرابط |
|---|---|
| المستودع | https://github.com/lya171280-cmd/void-runner |
| تحميل APK (أحدث إصدار) | https://github.com/lya171280-cmd/void-runner/releases/latest/download/VoidRunner-release.apk |
| صفحة الإصدارات | https://github.com/lya171280-cmd/void-runner/releases |
| اللعب في المتصفح (GitHub Pages) | https://lya171280-cmd.github.io/void-runner/VoidRunner.html |
| الـ CI (بناء APK + ويب) | https://github.com/lya171280-cmd/void-runner/actions |

## 🛡️ لعبة مدرعات 3D — Steel Arena 3D (من FAB_ASSETS_VAULT)

لعبة **دبابات** بمنظور علوي على حلبة دائرية، ٨ موجات، برج يصوّب تلقائياً، ودبابات Game-Ready
بـ rig كامل (دوران برج + زاوية مدفع + ارتداد). مبنية من أصول مستودعك الخاص `FAB_ASSETS_VAULT`.
الكود: [`3d-tanks/`](3d-tanks/README.md) — تحميل APK من Releases (وسم `v3d-tanks-1.0.0`).

## 🏎️ لعبة سباق 3D — Kart City 3D

لعبة **سباق كارتنغ** ثلاثية الأبعاد (٣ لفات ضد ٣ منافسين، نيترو، منصة بداية، شاشة نتيجة).
الكود في [`3d-kart/`](3d-kart/README.md) — تحميل APK: `builds/android/KartCity3D.apk` أو من Releases (وسم `v3d-kart-1.0.0`).

## 🆕 لعبة 3D — Rover Salvage 3D

نسخة **ثلاثية الأبعاد** كاملة من نفس الفكرة (مركبة، موجات، أسلحة) موجودة في مجلد [`3d/`](3d/README.md)
مع بناء APK تلقائي خاص بها (`.github/workflows/build-3d.yml`).
تحميل: `builds/android/RoverSalvage3D.apk` أو من صفحة Releases (وسم `v3d-1.0.0`).

## 📱 نسخة الأندرويد (APK) — جاهزة

الملف الموقَّع: **`builds/android/VoidRunner-release.apk`** (~60MB)

- شاشة **أفقية مقفلة**، وضع **immersive** (بدون أشرطة النظام)، اهتزاز خفيف عند الانفجارات.
- **عصا تحكم افتراضية** أسفل اليسار (اسحب إبهامك والمركبة تتبعه)، **إطلاق تلقائي** دائم،
  زر **BOMB** أسفل اليمين، وزر إيقاف ❚❚.
- الواجهة والخلفية تتمدد على أي نسبة شاشة (16:9 → 20:9) بدون أشرطة سوداء.
- يعمل على أندرويد 7.0+ بمعماريتي arm64 و armv7.

التثبيت: انسخ الملف إلى الهاتف وثبّته (اسمح بـ «تثبيت من مصادر غير معروفة»)، أو:
```bash
adb install -r builds/android/VoidRunner-release.apk
```
طريقة إعادة البناء من الصفر مشروحة في [APK_BUILD.md](APK_BUILD.md).

![phone](docs/shot_phone.png)

## التشغيل

### 1) نسخة الويب (الأسهل — لا تحتاج تثبيت)
```
python3 PLAY_GAME.py
# ثم افتح http://localhost:8000/VoidRunner.html
```
> لازم سيرفر HTTP — فتح `VoidRunner.html` مباشرة بالدبل كليك لا يعمل في المتصفحات الحديثة.
> (النسخة المصدّرة جاهزة داخل `builds/web/`: html + js + wasm + pck ≈ 43MB)

### 2) من محرك Godot
1. افتح `project.godot` بـ Godot **4.8** أو أحدث.
2. اضغط **F5**.

### 3) بناء نسخة تنفيذية
من Godot: `Project > Export…` (قوالب التصدير مثبتة) — إعدادات الويب جاهزة في `export_presets.cfg`.

## التحكم

| الإجراء | الكمبيوتر | الجوال |
|---|---|---|
| الحركة | `WASD` / `الأسهم` / سحب الماوس | العصا الافتراضية (اسحب في أي مكان أسفل يسار الشاشة) |
| الإطلاق | `Space` | تلقائي دائم |
| قنبلة | `X` | زر **BOMB** |
| إيقاف مؤقت | `P` / `Esc` / زر ❚❚ | زر ❚❚ |

## الميزات

- موجات لا نهائية، كل ٥ موجات **زعيم** يطلق وابلاً من النيران.
- ٦ أنواع أعداء بأنماط حركة مختلفة + شظايا نيزكية.
- تعزيزات: درع، إطلاق سريع، طلقات ثلاثية، حياة إضافية، قنبلة.
- نظام **متتالية (Combo)** يضاعف النقاط، ونجوم تقييم في نهاية الجولة.
- خلفية نجوم متعددة الطبقات + كواكب ومحطات فضائية عائمة.
- مؤثرات: انفجارات متحركة، شرارات، وميض، اهتزاز شاشة، بطء لحظي عند قتل الزعيم.
- صوت وموسيقى من حزم Kenney، وأصوات واجهة.
- واجهة **عربية / إنجليزية** قابلة للتبديل (مع دعم RTL وخط Cairo)، وحفظ أفضل نتيجة محليًا.
- دعم الجوال الكامل (لمس، عصا افتراضية، إطلاق تلقائي، شاشة أفقية مقفلة، immersive) + شاشة كاملة + إيقاف مؤقت.
- بناء **APK** جاهز للتثبيت (موقَّع) بجانب المشروع في `builds/android/`.

## الأصول — مجلد `art/kenney`

| الحزمة | الملفات |
|---|---|
| Space Shooter Remastered | 298 |
| Space Shooter Extension | 556 |
| Simple Space | 96 |
| Planets | 52 |
| Explosion Pack | 62 |
| Particle Pack | 192 |
| Smoke Particles | 77 |
| UI Pack - Sci-Fi | 819 |
| UI Pack | 868 |
| **المجموع** | **3020 ملف** (≈25MB) |

كلها موجودة داخل المشروع. اللعبة تستخدم **مجموعة منتقاة** جاهزة بأسماء بسيطة في:
`art/sprites` · `art/ui` · `art/digits` · `audio/sfx` (≈260 ملفًا)، بينما تبقى المكتبة الكاملة
في `art/kenney` معطّلة عن الفهرسة عبر `art/kenney/.gdignore` (لا تُصدَّر مع البناء ولا تبطئ المحرك).
قائمة الربط بين الاسم البسيط والأصل موجودة في `art/curated_manifest.json`.

## هيكل المشروع

```
project.godot
scenes/        main.tscn · game.tscn · player.tscn
scripts/       assets.gd · sfx.gd · game_state.gd · fx.gd
               main.gd (قوائم/إعدادات/إيقاف) · game.gd (الموجات والزعيم)
               player.gd · enemy.gd · bullet.gd · pickup.gd · starfield.gd
art/           sprites · ui · digits · kenney (المكتبة الكاملة) · explosions...
audio/sfx/     مؤثرات وموسيقى (ogg/wav)
fonts/         Kenney Future Narrow · Cairo · NotoKufiArabic · Tajawal
```

## 🐙 التطوير عبر GitHub

المشروع صار **مستودع Git جاهز للنشر** (آخر commit على فرع `main`):

```bash
git log --oneline          # تاريخ التطوير
git remote -v              # لا يوجد remote بعد
```

> ✅ المستودع منشور فعلًا على **https://github.com/lya171280-cmd/void-runner** مع إصدار `v1.0.1`
> يحمل APK موقَّعًا مبنياً بواسطة GitHub Actions، ونسخة الويب منشورة على Pages.

### النشر/التحديث على GitHub
```bash
./tools/publish_github.sh <اسم-حسابك>/void-runner <TOKEN> [--private]
```
ينشئ المستودع، يدفع الكود، ويُنشئ إصدارًا `v1.0.0` مرفقًا به ملف APK الموقَّع.
(التوكن يحتاج صلاحية `repo` — يُمرَّر كوسيط ولا يُحفظ على القرص.)

### ما يعمل تلقائيًا بعد النشر
| Workflow | الملف | الوظيفة |
|---|---|---|
| Build APK + Web | `.github/workflows/build.yml` | يستورد المشروع، يصدّر APK (release إن وُجدت الأسرار، وإلا debug)، يرفعه كـ artifact وعند الوسم `v*` يربطه بالإصدار |
| GitHub Pages | `.github/workflows/pages.yml` | ينشر نسخة الويب على `https://<user>.github.io/<repo>/VoidRunner.html` |

أسرار المستودع المطلوبة للتوقيع (اختياري):
`ANDROID_KEYSTORE_BASE64` · `ANDROID_KEYSTORE_USER` · `ANDROID_KEYSTORE_PASSWORD`

### أدوات المستودع
```bash
python3 tools/fetch_assets.py --curate   # تحميل مكتبة Kenney الكاملة + إعادة بناء المجموعة المنتقاة
python3 PLAY_GAME.py                     # تشغيل نسخة الويب محليًا
```
> المكتبة الخام (`art/kenney/`, 3020 ملف) **غير مرفوعة** للمستودع — تُجلب بالأمر أعلاه عند الحاجة.
> مزوَّد GitHub المتصل بهذه المحادثة غير مدعوم، لذلك الدفع يحتاج التوكن منك.

انظر [CONTRIBUTING.md](CONTRIBUTING.md) لخطوات المساهمة.

## الترخيص

- الكود: MIT — افعل ما تشاء.
- الأصول: **CC0** من [Kenney.nl](https://kenney.nl) (لا تحتاج حتى ذكر المصدر، لكنه واجب جميل).
- خط Cairo: SIL Open Font License.

انظر [CREDITS.md](CREDITS.md) للتفاصيل الكاملة.

</div>
