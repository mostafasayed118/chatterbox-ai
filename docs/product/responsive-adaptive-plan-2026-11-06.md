# خطة Responsive & Adaptive — ChatterBox AI

**التاريخ:** 2026-11-06
**المرجع:** `rewrite-core` @ `6fdfe73` (19 commits غير مدفوعة)
**السؤال:** هل التطبيق responsive/adaptive 100%؟

---

## 1) الحكم: لا — ليس 100%

التطبيق **مصمّم للموبايل الطولي (portrait) فقط**، وباقي الأحجام "بتشتغل" لكن مش متصمّمة.

### الأدلة (فحص المصدر)

| # | المشكلة | الدليل |
|---|---|---|
| R1 | **صفر `LayoutBuilder`** في 188 ملف → لا يوجد أي تخطيط يتفاعل مع المساحة المتاحة | `rg LayoutBuilder lib` = 0 |
| R2 | **صفر breakpoints** (لا compact/medium/expanded) | `rg breakpoint lib` = 0 |
| R3 | فحص عرض واحد فقط في المشروع كله | `empty_state.dart:19` (`width <= 333`) |
| R4 | **الشاشة الرئيسية تمتد بعرض الشاشة**: الشات + الـ composer + الشريط | `home_screen.dart:80-92` (`Column` بلا قيد) |
| R5 | **فقاعة الرسالة مقفولة على 320** حتى على تابلت 1024 | `answer_parts.dart:32` (`maxWidth: 320`) |
| R6 | **قائمة المحادثات بعرض الشاشة** بلا قيد | `conversations_screen.dart:300-314` |
| R7 | **الإعدادات والإعدادات المتقدمة بعرض الشاشة** | `settings_screen.dart:266-269`، `advanced_settings_screen.dart:335-340` |
| R8 | **الـ onboarding بعرض الشاشة** (نموذج 480 أنسب) | `onboarding_screen.dart:169-176` |
| R9 | **الـ bottom sheets بعرض الشاشة** وارتفاع نسبي بلا سقف | `prompt_library_sheet.dart:14-22`، `chat_search_sheet.dart:11-18` |
| R10 | **prompt/search sheets لا تعالج لوحة المفاتيح** (`viewInsets`) | `prompt_library_sheet.dart` / `chat_search_sheet.dart` |
| R11 | **الشاشة الرئيسية بلا `SafeArea` أفقي** → في الـ landscape ممكن المحتوى يدخل تحت الـ notch | `home_screen.dart:80` |
| R12 | **مصفوفة الاختبارات طولية فقط**: 320×640، 360×640، 360×780 — لا landscape ولا تابلت | `scale_overflow_test.dart:49-51` |
| R13 | كل اختبارات الشاشات الأخرى بتشتغل على 1000×2400 لكن **بلا أي تحقق من الشكل** — بتتأكد من عدم الـ overflow فقط | `settings_screen_test.dart:113`، `advanced_settings_screen_test.dart:18` |

### اللي هو كويس فعلاً (لا نكسره)

- مصفوفة `textScaler` حتى **2.0** على 320/360 + العربي/الإنجليزي (`scale_overflow_test.dart:54-61`).
- `SafeArea` في الـ composer والـ sheets والـ onboarding.
- نماذج boot/web/recovery مقيدة بـ `maxWidth: 480`.
- أهداف لمس 48×48 (`message_actions.dart:33`، `composer.dart:519`).
- RTL كامل + إصلاحات اتجاه الرسائل والعداد.

---

## 2) تعريف "100%" القابل للقياس

| البُعد | المصفوفة |
|---|---|
| العروض | 320 · 360 · 411 · 600 · 768 · 1024 · 1280 |
| الارتفاعات | 640 · 780 · 360 (landscape) · 1366 (تابلت) |
| النص | 1.0 · 1.5 · 2.0 |
| اللغات | AR · EN |
| الأوضاع | Light · Dark |
| الاتجاهات | Portrait · Landscape |

**معايير القبول:**

1. لا overflow في أي خلية.
2. المحتوى المقروء لا يتجاوز عرضًا أقصى محددًا ويتمركز أفقيًا.
3. الفقاعات تنمو على الشاشات الكبيرة (لا تفضل 320).
4. الـ sheets لها عرض أقصى وسقف ارتفاع، وتتعامل مع الكيبورد في الـ landscape.
5. `SafeArea` أفقي في كل الشاشات.
6. كل الاختبارات القديمة تفضل خضراء بدون تعديل سلوكها.

---

## 3) الخطة — 6 موجات

### R0 — الأساس (commit 1)
ملف واحد جديد: `lib/core/presentation/layout/app_layout.dart`
- `AppBreakpoints`: compact < 600 ≤ medium < 840 ≤ expanded < 1200 ≤ large.
- `AppContentWidth`: chat 840 · list 760 · settings 720 · form 480 · sheet 640.
- `ContentWidth` widget: `Align` + `ConstrainedBox(maxWidth)` + `alignment`.
- `WindowClass` + `context.windowClass` extension.
- اختبار وحدة/ودجت للتمركز والسقف.

### R1 — الشات (commit 2)
- `HomeScreen`: `SafeArea(top:false, bottom:false)` + `ContentWidth(chat)` حوالين الـ `Column`.
- `Composer`: `ContentWidth(chat)` حوالين المحتوى (مع إبقاء الخلفية full-bleed).
- `AnswerBubbleFrame`: `LayoutBuilder` → 320 على compact، 520 على ≥600.
- `EmptyState`: سقف 320 يفضل، لكن مساحة الراحة تكبر تلقائيًا (لا تغيير مطلوب).
- اختبار: عرض الفقاعة ينمو، المحتوى متمركز على 1024، لا overflow في landscape.

### R2 — الشاشات القائمة (commit 3)
- `ConversationsScreen`: `ContentWidth(list)`.
- `SettingsScreen`: `ContentWidth(settings)`.
- `AdvancedSettingsScreen`: `ContentWidth(settings)`.
- `OnboardingScreen`: `ContentWidth(form)`.
- `BootLoader` شاشة الخطأ: `ContentWidth(form)`.
- اختبار: كل شاشة ≤ السقف ومتمركزة على 1024.

### R3 — الـ Sheets (commit 4)
- الثلاثة sheets: `useSafeArea: true` + `constraints: BoxConstraints(maxWidth: 640)`.
- `prompt_library_sheet` + `chat_search_sheet`: `viewInsets.bottom` padding.
- ارتفاع الـ sheet: 0.8 عادي، 0.95 لو ارتفاع الشاشة < 480 (landscape).
- اختبار: عرض الـ sheet على 1024 ≤ 640، ولا overflow على 780×360 مع الكيبورد.

### R4 — مصفوفة الاختبارات (commit 5)
- `test/ui/adaptive_layout_test.dart`: عروض 320/360/411/600/768/1024/1280 + landscape 780×360 + textScale 1/2 + AR/EN.
- تحقق من السقف والتمركز وعدم الـ overflow لكل سطح.
- إضافة خلية landscape واحدة لمصفوفة `scale_overflow` الحالية (بدون مضاعفة كل الخلايا).

### R5 — التحقق على الجهاز والتسليم (commit 6 + build)
- Emulator: portrait + landscape (`adb shell settings put system user_rotation 1`) + `wm size 1600x2560` كتابلت.
- لقطات لكل شاشة.
- إعادة بناء APKs + تحديث `TESTER-GUIDE.md` بالـ hashes.
- `flutter analyze` + full suite.

---

## 4) قرارات تصميم مثبتة

| العنصر | القيمة | السبب |
|---|---|---|
| عرض الشات | 840 | عمود قراءة مريح على التابلت، مطابق لـ ChatGPT/Claude |
| عرض القوائم | 760 | قائمة محادثات مريحة |
| عرض الإعدادات | 720 | نماذج لا تتمدد بلا داعي |
| عرض النماذج | 480 | موجود مسبقًا في boot/recovery |
| عرض الـ sheet | 640 | قاعدة M3 للـ dialogs/sheets |
| فقاعة compact | 320 | semin موجود ومُختبر |
| فقاعة ≥600 | 520 | تستغل العرض بلا سطر طويل جدًا |
| breakpoints | 600 / 840 / 1200 | Material 3 window size classes |

**خارج النطاق الآن (Wave تالية):** split-view (master/detail) على التابلت، navigation rail، دعم desktop/web layout كامل. الخطة الحالية تجعل التطبيق **متجاوبًا وأمنًا** على كل المقاسات، لكنها لا تعيد تصميمه كـ desktop app.

---

## 5) حالة التنفيذ — R0..R5

### الـ commits

| الموجة | الـ commit | المحتوى |
|---|---|---|
| R0 | `9ed87b2` | `app_layout.dart`: breakpoints + content caps + `ContentWidth` + `WindowClass` (5 اختبارات) |
| R1 | `11e2214` | سقف الشات 840، composer تابع، فقاعة 320/520 (7 اختبارات) |
| R2 | `1e91035` | list 760 · settings/advanced 720 · onboarding/boot error 480 (4 اختبارات) |
| R3 | `0fc01da` | كل الـ sheets سقف 640 + `useSafeArea` + `viewInsets` + 0.95 لشاشة < 480 + scroll surface موحّد (4 اختبارات) |
| R4 | `ac1fc2a` | `adaptive_layout_test.dart` (320–1280 × scale 1/2 × AR/EN) + landscape sweep لكل سطح |

### البوابات عند `ac1fc2a`

- `flutter analyze --no-pub`: **No issues found**.
- `flutter test --no-pub`: **1198 اختبار ناجح** (كان 1187 قبل R4؛ +11 صافية).
- لم يُحذف أي اختبار. الاختبارات القديمة لمصفوفة 360/640 كما هي، وأُضيفت
  خلية landscape واحدة بدل مضاعفة كل الخلايا.

### التحقق على الجهاز (R5)

الجهاز: emulator `A16_API36` — شاشة 1080×2400 @420dpi = **411×914dp**.
الهاتف الحقيقي `13372704AR007777` كان مفصولًا، فالتجربة على الإيموليتور فقط.

| الحالة | المقاس | ما تم التحقق منه |
|---|---|---|
| هاتف طولي | 411×914dp | onboarding كامل (consent ثم Later)، الرئيسية، الـ composer ظاهر، لا قص |
| هاتف عرضي | 2400×1080 (rotation 1) | الرئيسية، شريط التطبيق بصفّين، الـ composer في الأسفل، الـ empty state قابل للتمرير |
| تابلت طولي | 800×1280dp | الرئيسية بعمود كامل (أصغر من سقف 840) |
| تابلت عرضي | **1280×800dp** | الشات عند **840** متمركز، Settings عند **720**، Chats عند **760**، prompt library sheet عند **640** — كلها متمركزة ولا عنصر مقطوع |

- تم ضبط المقاسات بـ `wm size 2560x1600` + `wm density 320` ثم استُرجعت
  بـ `wm size reset` + `wm density reset` + `wm user-rotation free`.
- على 780×360 (هاتف عرضي) يبقى نص الـ empty state تحت خط الطيّة داخل
  `SingleChildScrollView` — سلوك مقصود، وليس overflow (مغطى باختبار
  `every surface survives a landscape phone`).

### التسليم

`dist/` (مستبعد من git) أُعيد بناؤه من `fd84d0c`:

| الملف | الحجم | SHA-256 |
|---|---|---|
| `ChatterBox-AI-1.0.0-arm64-v8a-release.apk` | 51,259,659 B (~48.9 MB) | `37A43E56B51A3A2D68E7E67AFB7EC96139807BA3F9C97BDEEBB1E49524A02DB8` |
| `ChatterBox-AI-1.0.0-universal-release.apk` | 128,344,214 B (~122.4 MB) | `4B1E1E14A2E312B7D3F6D6F5D9A09B6E98D1948ECC407DE3CBCE12669AC149BC` |

- التوقيع: release keystore، شهادة SHA-256
  `3fb3c6bc…b5e99552` (تم التحقق بـ `apksigner verify --print-certs`).
- `android/key.properties` حُذف بعد البناء.
- `TESTER-GUIDE.md` حُدِّث بالحجم والهاش وأُضيف بند اختبار الشاشات الكبيرة/العرضي.

### ما لم يُختبر بعد

- الهاتف الحقيقي (كان مفصولًا) — يلزم إعادة تجربة سريعة عند توصيله.
- ترجمة الصوت: مزود الـ transcription يرجع gRPC `UNIMPLEMENTED`.

### تحقق إضافي على الإيموليتور (2026-11-06، بعد إعادة المحاولة)

أُعيد ضبط الإيموليتور على 411×914dp وأُدخل مفتاحا River وExa يدويًا
(بدون طباعة أي منهما في السجل):

- **بحث الويب الحيّ — ناجح.** بسؤال `latest stable Flutter release 2026`
  مع تفعيل زر الكرة الأرضية، رجع الرد بجدول إصدارات Flutter حتى
  `3.47.6 / 3.13.5` ومصادر مرقّمة `[1]`–`[5]`، والعدّاد
  `Context 1.2K / 100.0K · 459`. قبل ذلك فشل الطلب الأول لأن
  `adb shell input text` بعت أول كلمة فقط (المسافات) — أُعيد بـ `%s`.
- **paging لمحادثة أكبر من 100 رسالة — ناجح.** بُثّت 65 دفعة
  (≈120 رسالة) عبر mock محلي متوافق مع OpenAI على
  `adb reverse tcp:8000` و`http://127.0.0.1:8000/v1`. بعد
  `force-stop` وفتح المحادثة من جديد (تحميل آخر 100 رسالة فقط)،
  التمرير لأعلى حمّل الرسائل الأقدم وظهرت البداية (`m2`…`m6`).
  أُعيد بعدها الـ base URL إلى `https://api.river.ai/v1` وحُذفت
  محادثة الاختبار.

---

## 6) R6 — جولة تحقق بعد R5 (commit `7029bf9` + `fd84d0c`)

أُعيد فحص الأسطح اللي المصفوفة ما بتوصلها، عند أصعب خلية
(**320dp × text scale 2.0**، عربي وإنجليزي):

| السطح | النتيجة قبل | الإصلاح |
|---|---|---|
| جداول الماركداون في ردود المساعد | أعمدة `FlexColumnWidth` بتضغط كل خلية في عرض الفقاعة → صفوف بطول الشاشة (اختبار كشف 2049px زيادة) | `IntrinsicColumnWidth` + سكرول أفقي (الباكدج بيلف الجدول تلقائيًا) |
| أزرار Remove key / Save في بلاطة Web search | `Row` بيطلع برّه بـ 202px في اللغتين | `Wrap` بنفس نمط قسم الـ API key |
| اختيار الثيم Light/Dark/System | `SegmentedButton` بيقسم العرض بالتساوي → الكلمة بتتكسر ("Ligh t"، "Syste m") | `Wrap` من `ChoiceChip` لما الـ scale > 1.3؛ الـ segmented يفضل هو الافتراضي |

- 6 اختبارات جديدة في `test/ui/adaptive_edges_test.dart` (جدول 320 ×2،
  جدول landscape ×2، بلاطة البحث عربي/إنجليزي، الثيم عربي/إنجليزي).
- البوابات عند `fd84d0c`: `flutter analyze` نظيف · **1204 اختبار ناجح**.
- تحقق بصري على الجهاز لنفس الخلية (320dp × 2.0): الجدول بيسكرول
  أفقيًا (عمود Released ظهر بالسحب)، وأزرار البحث على سطرين، وشرائح
  الثيم كاملة بدون كسر.
- أُعيد ضبط الجهاز إلى 411×914dp بعد الاختبار.

## 7) الحكم النهائي

**نعم — responsive/adaptive 100% داخل التعريف القابل للقياس في القسم 2:**
كل الأسطح من 320 لـ 1280dp، طولي/عرضي، نص 1×–2×، عربي/إنجليزي،
فاتح/غامق: مفيش overflow، والمحتوى المقروء مقيّد ومتمركز، والـ sheets
مقيّدة 640 ومعالجة للكيبورد، والجداول بتسكرول أفقيًا.

**تم بعد الحكم:** two-pane (قائمة المحادثات + الشات جنب بعض) على
العروض ≥840dp — القسم 8.

**اللي لسه برّه التعريف (تحسينات مش أخطاء):**

- navigation rail بدل شريط الإجراءات على العروض الكبيرة (Settings لسه route كامل).
- تخطيط desktop/web كامل.

---

## 8) R7 — Two-pane على التابلت (commit `07d57a3`)

عند عرض **≥ 840dp** (`AppBreakpoints.medium`) شاشة الشات بقت shell من بانلين:

```
[ ConversationsPane 360dp ] | [ ChatPane: الباقي، سقف 840 متمركز ]
```

- **القائمة:** هيدر "Chats" + زر محادثة جديدة + بحث + صفوف، بنفس
  `ConversationsScreen` بعد إضافة وضع `embedded`.
- **وضع `embedded`:** مفيش Back، وفتح محادثة أو إنشاء واحدة بيعمل
  تحديث للشات من غير `Navigator.pop`؛ الشاشة المستقلة (الموبايل) زي ما هي.
- **زر Chats** في شريط الشات بيتخفي في الـ split (القائمة ظاهرة).
- **RTL:** الـ Row بينعكس تلقائيًا — القائمة يمين والشات شمال.
- **الكيبورد:** الـ chat pane هو اللي بيتقلّص (الـ outer scaffold
  بـ `resizeToAvoidBottomInset: false`) عشان الـ inset ما يتخصمش مرتين.
- **Settings/Onboarding:** لسه routes كاملة؛ مفيش navigation rail في R7.

### الاختبارات

- `test/features/chat/presentation/screens/adaptive_shell_test.dart` — 7 اختبارات:
  840/1024، إخفاء زر Chats، اختيار محادثة بدون pop، زر + في البانل،
  الموبايل (push زي الأول)، ترتيب RTL، وscale 2.0.
- `adaptive_layout_test` بقى بيقيس عمود القراءة **جوه الـ chat pane**
  (سقف 840 + تمركز) لكل خلية، وبيتأكد من وجود البانل عند ≥840.
- اختبارات الشات اللي مش بتخص الـ shell اتنقلت لـ 800px (تحت الـ breakpoint)
  للحفاظ على نيتها الأصلية؛ مفيش اختبار اتشال.
- البوابات عند `07d57a3`: `flutter analyze` نظيف · **1211 اختبار ناجح**.

### التحقق على الجهاز

- الإيموليتور على **1280×800dp**: البانلين ظهروا، الهيدرين متحاذيين،
  والـ divider واضح.
- اختيار "What" من القائمة بدّل الشات من غير ما يقفل الشاشة.
- زر **+** في البانل أنشأ محادثة جديدة (ظهرت في القائمة والشات فاضي)
  من غير pop.
- فتح الكيبورد: الشات اتقلّص والـ composer فضل فوق الكيبورد بالظبط.
- Cold boot على 1280 اتعمل مرتين؛ مرة واحدة ظهر ANR عابر وقت ما
  `com.google.android.gms` نفسه كان بيفشل في الـ startup (ضغط إيموليتور)،
  وما اتكررش بعد إعادة التشغيل. مش هنج في كود التطبيق.
- رجّعت الجهاز لـ 411×914dp بعده.

### التسليم (نسخة R7)

| الملف | الحجم | SHA-256 |
|---|---|---|
| `ChatterBox-AI-1.0.0-arm64-v8a-release.apk` | 51,259,659 B (~48.9 MB) | `8E55DEDF610EE7658A596472E1F6CC00D05A7EB98E0B78B7B9E176B60E0306E7` |
| `ChatterBox-AI-1.0.0-universal-release.apk` | 128,344,214 B (~122.4 MB) | `4C17CB840B1C52E654B60DC10094694DB8DF75102FB8221B97B24419CF317767` |

- التوقيع متحقق للنسختين (نفس شهادة الإنتاج).
- `TESTER-GUIDE.md` اتحدّث بالهاشات + بند اختبار الـ two-pane.




