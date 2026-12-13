# الإضافات (Addons) — Island Hopper 3D v1.2.0

كل الإضافات مثبّتة داخل `addons/` وتعمل فعليًا في اللعبة (ليست توثيقًا فقط)،
وقد تحقّقتُ من تحميلها بدون أخطاء على **Godot 4.8** ومن عملها على أندرويد
(كلها GDScript خالصة — لا مكتبات أصلية، فلا تكبر الحزمة ولا تنكسر عند التصدير).

| الإضافة | الإصدار | الحجم | ما تفعله في اللعبة |
|---|---|---|---|
| **Phantom Camera** | v0.12.1.1 | 1.8M | الكاميرا المطارد للسلطعون أصبحت `PhantomCamera3D` + `PhantomCameraHost`، مع بديل `SpringArm3D` تلقائي إن غابت الإضافة. |
| **Beehave** | v2.9.3 | 322K | شجرة سلوك (Behaviour Tree) تشغّل «السلطعون الآلي» الذي يلعب المرحلة في اختبارات CI بدل النقل القسري للاعب. |
| **Dialogue Manager** | v4.2.0 | 759K | نصوص إرشادات المراحل بالعربية في `dialogue/hints.dialogue` بدل نصوص مكتوبة داخل الكود، وتُعرض عبر لوحة إرشاد جديدة في الـ HUD. |
| **GUT** | v9.7.1 | 2.6M | 18 اختبارًا / 98 تحقّقًا (تخطيط الجزر، الفيزياء، منطق السلطعون الآلي). |
| **virtual_joystick** | — | 58K | عصا التحكم اللمسية الأصلية للعبة (بقيت كما هي). |

مستبعدة عن قصد:

- **limboai** — تحتاج GDExtension مبنية لـ 4.8 وحجمها كبير، وBeehave تكفي.
- **debug_draw_3d** — مكتبة أصلية تُعطّل التشغيل عبر سطر الأوامر وتضخّم الحزمة.
- **scatter 4.0** — من عصر Godot 4.0 وغير متوافقة.

## Beehave: السلطعون الآلي

```
CrabBot (scripts/gameplay/behaviour/crab_bot.gd)
├─ Board (Blackboard)          brain → CrabBrain
└─ CrabTree (BeehaveTree)
   └─ Root (Selector)
      ├─ Rescue  (Sequence): IsDrowning  → Rescue
      ├─ Collect (Sequence): ShellInSight → SeekShell   (يقفز/يندفع عند التعليق)
      └─ GoGoal: يمشي إلى مقام المرحلة
```

ملاحظات تنفيذية مهمة (لتفادي أخطاء إعادة التنفيذ):

- فئات Beehave هي `class_name` في GDScript، لذلك `ClassDB.class_exists("BeehaveTree")`
  ترجع `false`؛ التحميل يجب أن يكون عبر المسارات في `CrabBot.PATHS`.
- يجب ضبط `tree.blackboard` صراحةً، وإلا أنشأت الشجرة لوحة خاصة بها ولن ترى `brain`.
- يجب بناء الشجرة كاملة **قبل** إضافة `BeehaveTree` إلى المشهد، لأن `_ready()`
  تأخذ `get_child(0)` كجذر.
- `act_rescue.gd` تُرجع `FAILURE` عمدًا: النجاة خطوة استرداد وليست هدفًا، و`SUCCESS`
  كان يجعل الـ Selector يتوقف عن الجمع بعد أول سقوط في الماء.
- إضافة `PhantomCameraManager` و`BeehaveGlobalDebugger` كـ autoload في `project.godot`
  ضرورية، وإلا سجّلت الإضافتان أخطاء عند التشغيل.

## Phantom Camera

- الهرم: `ChaseCamera → Pitch → PhantomCamera3D`، و`PhantomCameraHost` **ابن**
  لـ `Camera3D` (يقرأ الكاميرا من `get_parent()`).
- `follow_mode = NONE` لأن ياو/بيتش الكاميرا يُداران يدويًا (سحب الإصبع على النصف
  الأيمن من الشاشة)، فتبقى الكاميرا كما هي تمامًا مع الاستفادة من انتقالات الـ host.
- يُبنى الريج مؤجّلًا (`call_deferred`) بعد دخول العقدة للمشهد، وإلا قرأ الـ host
  تحويلًا غير صالح وملأ السجل أخطاء.
- إن غابت الإضافة لأي سبب، يعود الكود تلقائيًا إلى `SpringArm3D` (`use_phantom_camera`).

## تشغيل الاختبارات

```bash
GODOT=/home/user/tools_godot/Godot_v4.8-stable_linux.x86_64
# اختبارات الوحدة (GUT)
$GODOT --headless --path . -s addons/gut/gut_cmdln.gd \
        -gdir=res://tests/unit -ginclude_subdirs -gexit
# اختبار اللعب الكامل بالذكاء الاصطناعي (Beehave)
$GODOT --headless --path . -- --playtest
# اختبار شجرة السلوك السريع
$GODOT --headless --path . -- --bottest
```

آخر نتيجة: `18 tests / 98 asserts` ناجحة، و`--playtest` ينهي المرحلة الأولى
7/7 أصداف في ~6.5 ثانية محاكاة بلا لمس اللاعب.
