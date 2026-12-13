# 🏝️ قافز الجزر — Island Hopper 3D

لعبة ثلاثية الأبعاد بمحرك **Godot 4.8**: سلطعون يقفز بين جزر معلّقة ويجمع الأصداف.
أصول Fab (Toon Tropical Lite + CosmoKit) مضمّنة داخل اللعبة، واجهة عربية، مصمّمة للجوال أولاً.

| اللعبة | المجلد | APK |
|---|---|---|
| 🏝️ **Island Hopper 3D** | [`3d-island/`](3d-island/README.md) | `IslandHopper3D.apk` |

## 📥 التحميل

من صفحة **Releases** → وسم `v3d-island-1.1.0`.

## 🛠️ البناء

```bash
godot --headless --import --path 3d-island
godot --headless --path 3d-island --export-release "Android" build/android/IslandHopper3D.apk
```

## 📄 الترخيص

- الكود: MIT (انظر `LICENSE`)
- الأصول: Fab مجانية — **استخدام شخصي، لا يُعاد توزيعها** (التفاصيل في `CREDITS.md`)
