# 🎮 3D Games — ألعاب ثلاثية الأبعاد

مجموعة ألعاب **3D** بمحرك Godot 4.8، أصول مجانية (Kenney + Fab)، و APK موقّع جاهز للجوال.

| اللعبة | المجلد | النوع | APK |
|---|---|---|---|
| 🏙️ **سرعة المدينة — City Rush 3D** | [`3d-city/`](3d-city/README.md) | مدينة مفتوحة كرتونية · ٤ كاميرات (Phantom Camera) · جويستيك لمس · دريفت · مرور | `CityRush3D.apk` |
| 🛡️ **حلبة الفولاذ — Steel Arena 3D** | [`3d-tanks/`](3d-tanks/README.md) | مدرعات · ٨ موجات · برج يصوّب تلقائياً | `SteelArena3D.apk` |

## 📥 التحميل

من صفحة **Releases**:
- City Rush 3D → وسم `v3d-city-1.0.1`
- Steel Arena 3D → وسم `v3d-tanks-1.0.0`

كل إصدار يحوي **ملف APK واحد فقط** للعبة نفسها.

## 🛠️ البناء

```bash
godot --headless --import --path 3d-city
godot --headless --path 3d-city --export-release "Android" build/android/CityRush3D.apk

godot --headless --import --path 3d-tanks
godot --headless --path 3d-tanks --export-release "Android" build/android/SteelArena3D.apk
```

الإعدادات الكاملة في [`APK_BUILD.md`](APK_BUILD.md).

## 🤖 CI

`.github/workflows/build-3d.yml` يبني اللعبتين (matrix) على أي دفعة تلمس مجلداتهما،
ويعلّق الـ APK على الإصدار عند وسم `v3d-*`.

## 📄 الترخيص

- الكود: MIT (انظر `LICENSE`)
- الأصول: Kenney (CC0) و Fab المجانية (استخدام شخصي، لا تعاد توزيعها) — التفاصيل في `CREDITS.md`
