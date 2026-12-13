# الإضافات وأدوات التطوير — Island Hopper 3D v1.3.0

هذا المستند يوثّق **كل** إضافة/أداة مستخدمة فعليًا: المصدر، الترخيص، الإصدار،
أين تُستخدم بالضبط، الاختبارات، والنتائج. الخريطة الكاملة مُولَّدة آليًا في
`docs/ARCHITECTURE.md` عبر `godot --headless --script tools/gen_docs.gd`.

## جدول سريع

| الأداة | الإصدار | الترخيص | النوع | الدور الفعلي في المشروع |
|---|---|---|---|---|
| **Godot State Charts** | 0.22.5 | MIT | إضافة (داخل اللعبة) | آلة حالة الجلسة: menu/playing/paused/clear/gameover/finished |
| **Phantom Camera** | 0.12.1.1 | MIT | إضافة (داخل اللعبة) | كاميرا `PhantomCamera3D` + `PhantomCameraHost` مع بديل SpringArm |
| **Beehave** | 2.9.3 | MIT | إضافة (داخل اللعبة) | شجرة سلوك السلطعون الآلي التي تلعب المرحلة في الاختبارات |
| **Dialogue Manager** | 4.2.0 | MIT | إضافة (داخل اللعبة) | نصوص إرشادات المراحل في `dialogue/hints.dialogue` |
| **GUT** | 9.7.1 | MIT | أداة اختبار | 25 اختبار / 110 تحقّق |
| **virtual_joystick** | 1.0 | (أصلية في المشروع) | إضافة (داخل اللعبة) | عصا التحكم اللمسية |
| **Jolt Physics** | مدمج في Godot 4.8 | MIT | محرّك فيزياء | `physics/3d/physics_engine = "Jolt Physics"` |
| **gdtoolkit** (`gdformat`, `gdlint`) | 4.x | MIT | أداة طرفية | تنسيق/فحص ثابت لكل سكربت قبل كل كوميت |
| **`tools/check.sh`** | — | — | أتمتة داخلية | بوّابة تطوير واحدة: تنسيق → فحص → استيراد → اختبارات → لعب آلي → أداء |
| **`tools/gen_docs.gd`** | — | — | أتمتة داخلية | توليد `docs/ARCHITECTURE.md` من الكود الفعلي |

---

## 1) Godot State Charts 0.22.5

- **المصدر:** https://github.com/derkork/godot-statecharts — MIT.
- **لماذا:** كان تدفّق الجلسة `enum State` مكتوبًا يدويًا مع ~12 بوابة `if state != State.X`
  وإسنادات مباشرة `state = State.X`؛ لا يمكن اختبار شرعية الانتقالات.
- **أين:** `scripts/gameplay/game_flow.gd` (يبني المخطط في الكود)، ويُستدعى من
  `scripts/game.gd` عبر `_set_phase()` / `flow.fire()`.
- **المخطط الفعلي:**
  ```
  StateChart → Run (Compound)
    Menu ─start→ Playing ⇄pause/resume⇄ Paused
    Playing ─stage_cleared→ Clear ─next_stage→ Playing | ─all_clear→ Finished
    Playing ─stage_failed→ GameOver ─retry→ Playing | ─to_menu→ Menu
    Paused/Clear/Finished ─to_menu→ Menu
  ```
- **مشاكل تكامل حقيقية واجهتها وحلّتها:**
  - `StateChart._ready()` يشترط **طفلًا واحدًا** عند دخوله الشجرة ⇒ يُبنى المخطط كاملًا قبل `add_child`.
  - `Transition.to` يُحلّ نسبةً إلى عقدة الانتقال (ابنة الحالة) ⇒ `../../<State>` لا `../<State>`.
- **اختبارات:** `tests/unit/test_game_flow.gd` (7 اختبارات): بدء، pause⇄resume،
  رفض الانتقال غير الشرعي (لا يمكن «إنهاء مرحلة» من القائمة)، clear→next، مسارات gameover،
  وقيمة `phase_changed(previous, now)`.
- **قيود:** الإضافة تُشحن داخل الـ APK (~197 KB) لأن الآلة تُستخدم وقت اللعب فعلًا.

## 2) Phantom Camera 0.12.1.1

- **المصدر:** https://github.com/ramokz/phantom-camera — MIT.
- **أين:** `scripts/gameplay/chase_camera.gd` (يُبنى `PhantomCamera3D` + `PhantomCameraHost` مؤجّلًا).
- **التكامل:** `PhantomCameraHost` **ابن** لـ `Camera3D` (يقرأ الكاميرا من `get_parent()`)،
  و`follow_mode = NONE` لأن الدوران يدوي باللمس، مع بديل `SpringArm3D` تلقائي إن غابت الإضافة.
- **اختبار:** لقطة `p_play.png`/`p_pause.png` بالكاميرا الحقيقية، و`--playtest` يطبع
  `phantom_camera=true`، واللاعب يتحرك بالنسبة للكاميرا.

## 3) Beehave 2.9.3

- **المصدر:** https://github.com/bitbrain/beehave — MIT.
- **أين:** `scripts/gameplay/behaviour/*` + `crab_brain.gd` + `crab_bot.gd`.
- **الشجرة:** `Selector[ Sequence[IsDrowning → Rescue], Sequence[ShellInSight → SeekShell], GoGoal ]`.
- **أخطاء أُصلحت بفضلها (موثّقة في الالتزامات):** الأصداف كانت أعلى من مجال الالتقاط،
  وفرع النجاة كان يُرجع `SUCCESS` فيوقف الجمع، والاندفاع/القفز عند التعليق.
- **اختبار:** `--playtest` ينهي المرحلة الأولى **7/7 في ~8 ثوانٍ محاكاة**، و`--bottest` يطبع التقدّم،
  و6 اختبارات وحدة لمنطق `CrabBrain`.
- **تفسير التكامل:** فئات Beehave هي `class_name` وليست ClassDB ⇒ تُحمّل عبر المسارات،
  و`tree.blackboard` يجب ضبطه صراحةً، والشجرة تُبنى قبل إضافتها للمشهد.

## 4) Dialogue Manager 4.2.0

- **المصدر:** https://github.com/nathanhoad/godot_dialogue_manager — MIT.
- **أين:** `dialogue/hints.dialogue` (مستورد كـ `DialogueResource`)، `scripts/ui/hint_director.gd`،
  ولوحة `show_hint()` في `scripts/ui/hud.gd`.
- **ملاحظة تكامل:** يلزم تفعيل `plugin.cfg` في `[editor_plugins]` ليُسجّل مستورد `.dialogue`
  (بدونه يفشل `load()` برسالة «No loader found»).
- **اختبار:** استدعاء `get_next_dialogue_line()` أعاد النصوص العربية الثلاث بنجاح،
  ولقطة `p_play.png` تُظهر لوحة الإرشاد العربية داخل اللعب.

## 5) GUT 9.7.1

- **المصدر:** https://github.com/bitwes/Gut — MIT.
- **الاستخدام:** `godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit`.
- **التغطية:** 25 اختبارًا / 110 تحقّقًا: تخطيط الجزر الثلاث، فيزياء القفز/الاندفاع/الحواف،
  منطق السلطعون، وآلة الحالة.
- **استثناء مقصود في الحزمة:** `addons/gut/*` و`tests/*` مستبعدة من الـ APK عبر `exclude_filter`.

## 6) Jolt Physics (مدمج)

- **التغيير:** `physics/3d/physics_engine = "Jolt Physics"` في `project.godot`.
- **السبب:** محرّك Godot الرسمي يخلف Jolt في دقة التصادم السريع (الاندفاع/المنصات المتحركة)
  والأداء على أندرويد. اللعبة تعتمد على `move_and_slide` + مناطق التقاط دقيقة.
- **التحقق:** 25/25 اختبار، `--playtest` 7/7، و`--perf` بلا أخطاء فيزياء، والقفزات تبقى كما هي
  (`test_physics.gd` يثبت ارتفاعات القفز والاندفاع).

## 7) gdtoolkit + tools/check.sh

- **المصدر:** https://github.com/Scony/godot-gdscript-toolkit — MIT (`pip install gdtoolkit`).
- **الاستخدام:** `gdformat scripts/ tests/` (تنسيق قسري)، `gdlint` (فحص)، وكلاهما داخل `tools/check.sh`.
- **النتيجة:** `gdlint: Success: no problems found` و`gdformat --check` يمرّ على 30 ملفًا.
- **قاعدة معطّلة عمدًا:** `class-definitions-order` (المشروع يجمع الأعضاء حسب الميزة)، موثّقة داخل `gdlintrc`.

## 8) tools/check.sh (بوّابة التطوير)

```
1/6 gdformat --check      2/6 gdlint          3/6 godot --import
4/6 GUT (25/110)          5/6 --playtest     6/6 --perf
```
آخر تشغيل: كل البوابات خضراء (`✓ all gates green`). هذا هو المسار الوحيد المقبول قبل أي إصدار.

## أدوات رُفضت ولماذا

| الأداة | السبب التقني |
|---|---|
| **limboai** | GDExtension مبنية لـ 4.8 فقط وحجمها كبير؛ Beehave تغطي الاحتياج بـ GDScript خالص. |
| **debug_draw_3d** | مكتبة أصلية تُفشل التشغيل عبر سطر الأوامر/headless، وتضخّم APK. |
| **scatter 4.0** | من عصر Godot 4.0، وغير متوافقة مع 4.8. |
| **Terrain3D** | لعبة جزر صغيرة معلّقة، لا تحتاج تيرين ضخم؛ تكلفة/فائدة غير مبرَّرة. |
| **godot-jolt (إضافة)** | مدمج الآن في المحرك — لا داعي لحزمة GDExtension خارجية. |
| **Dialogic 2** | أثقل بكثير من الحاجة (نصوص إرشاد فقط)، وDialogue Manager أخف وأبسط تكاملًا. |
