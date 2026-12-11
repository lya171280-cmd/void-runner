# المساهمة / Contributing

<div dir="rtl">

## تشغيل المشروع محليًا
```bash
git clone <repo-url> && cd kenney-void-runner
godot --headless --import --path .      # مرة واحدة (أو افتح المشروع بالمحرر)
godot --path .                          # تشغيل اللعبة
```

## فرع جديد
```bash
git checkout -b feat/my-idea
# …عدّل…
git commit -m "feat: وصف قصير"
git push -u origin feat/my-idea
```
ثم افتح Pull Request إلى `main`. الـ CI سيبني نسخة الويب والـ APK تلقائيًا كـ artifact.

## الأصول الكاملة (اختياري)
المشروع يحتوي على المجموعة المنتقاة فقط. لو أردت مكتبة Kenney الكاملة:
```bash
python3 tools/fetch_assets.py --curate
```

## قواعد الكود
- GDScript مع أنواع صريحة (`func f() -> void:`)، بدون `push_warning` في مسار اللعب.
- كل نص يظهر للاعب لازم يكون في `game_state.gd` بالعربي **و**الإنجليزي.
- اختبر على نسبة شاشة ضيقة (844×390) قبل الـ PR: `--resolution 844x390`.

</div>

## English quick notes

* Engine: **Godot 4.8** (GL Compatibility renderer). Open the folder, not the `.godot` cache.
* Commits follow Conventional Commits (`feat:`, `fix:`, `chore:`, `docs:`).
* Touch controls live in `scripts/game.gd` (`_set_pad`), menus in `scripts/main.gd`.
* Never commit keystores — the release workflow reads them from repository secrets
  (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_USER`, `ANDROID_KEYSTORE_PASSWORD`).
