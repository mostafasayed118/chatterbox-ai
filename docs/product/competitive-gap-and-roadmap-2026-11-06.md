# ChatterBox AI — التحليل التنافسي وخارطة الطريق الشاملة

**التاريخ:** 2026-11-06
**النطاق:** مراجعة قراءة فقط لكود `rewrite-core` + مصادر عامة للمنافسين. لم يُعدَّل أي كود تطبيقي.
**الهدف:** تحديد ما ينقص ChatterBox ليصبح منتجًا مكتملًا بمستوى المنتجات الكبيرة، وترتيب ذلك في موجات قابلة للتنفيذ.

---

## 1) الملخص التنفيذي

ChatterBox اليوم **عميل AI شخصي ناضج تقنيًا** لكنه ليس بعد «منتجًا كاملًا» بمقاييس 2026. هو يتفوق على معظم المنافسين في ثلاث نقاط نادرة:

1. **الخصوصية الحقيقية**: تشفير كل حقل في SQLite بمفتاح AES-256-GCM داخل Keystore، كود استرداد لمرة واحدة، لا حسابات ولا سيرفر، ومفتاح المستخدم (BYOK) لا يمر بأي طرف ثالث.
2. **العربية أولًا**: RTL كامل، ترجمة AR/EN، OCR عربي على الجهاز، وتنسيق أرقام/تواريخ محلي.
3. **خط أنابيب مرفقات أوسع من المتوقع**: نص/PDF (طبقة نصية أو صفحات مرسومة)/صور مع إزالة EXIF/صوت (تحويل)/فيديو (إطارات)/قاموس لغات.

لكنه متأخر في **الطبقة التي تحوّل الشات إلى مساعد**: الذاكرة، المساحات/المشاريع، البحث الدلالي، الأدوات وMCP، Artifacts، مفسّر الكود، توليد الصور/الملفات، الصوت الحواري، المهام المجدولة، والمشاركة/المزامنة.

**التوصية الإستراتيجية:** لا نطارد ChatGPT/Claude في كل شيء. نبني أولًا **P0 = parity الأساس** (6–8 أسابيع)، ثم **P1 = طبقة القوة** (10–14 أسبوعًا)، ونستخدم التميّز (عربي + خصوصية + BYOK + local-first) كخندق لا تستطيع المنتجات السحابية تقليده بسهولة.

**تقدير إجمالي** لمطور واحد بدوام كامل: P0 ≈ 6–8 أسابيع، P1 ≈ 10–14، P2 ≈ 14–20، P3 (حسابات/فرق) ≈ 12+.

---

## 2) المنهجية والمصادر

- **كود المشروع:** قراءة `lib/`, `test/`, `README.md`, `PRIVACY.md`, `pubspec.yaml` على `rewrite/core` (HEAD `07b05f2`)، 1,133 اختبارًا ناجحًا، `flutter analyze` نظيف.
- **المنافسون:** صفحات رسمية + أدلة إصدارات 2026 + مصادر ثانوية للمقارنة. كل ادعاء بجواره رابطه.
- **القيود:** لا تركيب APK ولا تفكيك ولا APIs خاصة. لقطات المتاجر وإشارات المراجعات تُقرأ كإشارات لا كإحصاءات.

### المصادر الأساسية

| المصدر | الرابط |
|---|---|
| ChatGPT capabilities | https://help.openai.com/en/articles/9260256-chatgpt-capabilities-overview |
| ChatGPT release notes (2026) | https://help.openai.com/en/articles/6825453-chatgpt-release-notes |
| ChatGPT pricing/features | https://chatgpt.com/pricing/ |
| Claude (official) | https://claude.com/ |
| Claude features 2026 (secondary) | https://softwired.com.au/post/claude-features-explained |
| Claude platform matrix (secondary) | https://learn.techwithdarin.com/guides/claude-app/ |
| Claude deep features (secondary) | https://suprmind.ai/hub/claude/features/ |
| Gemini features 2026 (secondary) | https://softwired.com.au/post/gemini-features-explained |
| Gemini Deep Research | https://gemini.google/overview/deep-research/ |
| Gemini Canvas | https://gemini.google/overview/canvas/ |
| Gemini release notes | https://gemini.google/release-notes/ |
| Perplexity getting started | https://www.perplexity.ai/hub/getting-started |
| Perplexity changelog 2026 | https://www.perplexity.ai/changelog/what-we-shipped--march-27-2026 |
| Open WebUI features | https://docs.openwebui.com/features/ |
| LibreChat features | https://www.librechat.ai/ |
| LibreChat compatibility matrix | https://www.librechat.ai/docs/compatibility |

---

## 3) خريطة المنافسين

| المنتج | نموذج العمل | القوة الأساسية | ما لا يقدّمه |
|---|---|---|---|
| **ChatGPT** | اشتراك + API | أوسع منظومة: Voice + Projects + Tasks + Memory + GPTs/Plugins + Deep Research + Work + Images | لا يعمل بدون حساب/سحابة؛ الخصوصية المحلية محدودة؛ ازدحام ميزات |
| **Claude** | اشتراك + API | Artifacts + Projects + Skills + MCP + Research + Cowork + Design/Slides/Docs | لا تشفير محلي على الجهاز؛ الاعتماد على السحابة؛ أسعار أعلى |
| **Gemini** | اشتراك + مساحة Google | Live متعدد الوسائط + Deep Research + Canvas + تكامل Workspace + Notebook | مرتبط بمنظومة Google؛ الخصوصية والتحكم محدودان |
| **Perplexity** | اشتراك/إعلانات | بحث بمصادر + Spaces + Tasks + Computer + Comet | ليس عميلًا عامًا للنماذج؛ التخصيص العميق محدود |
| **Open WebUI / LibreChat** | مفتوح المصدر/استضافة ذاتية | تعدد المزودين + RAG + Tools/MCP + RBAC + Agents + Artifacts + Code Interpreter | تحتاج سيرفر وإدارة؛ ليست تطبيقات موبايل أصلية بنفس الصقل |

**الخلاصة:** الفجوة الحقيقية ليست «موديل أذكى» — الموديل عندك (BYOK) — بل **الطبقة حول الموديل**: الذاكرة، السياق الدائم، الأدوات، المخرجات، والوصول السريع من الموبايل.

---

## 4) وضع ChatterBox الحالي

### 4.1 ما هو موجود فعلًا (بالأدلة)

| المحور | القدرة | الدليل |
|---|---|---|
| الشات | Streaming + Stop + Retry/Regenerate + Edit last turn | `chat_provider.dart`, `chat_turn_runner.dart` |
| التنسيق | Markdown + كود LTR داخل RTL + نسخ الرد | `answer_parts.dart`, `code_block.dart` |
| النماذج | قائمة حية + اختيار محفوظ + إعادة محاولة/مهلة/تصنيف أخطاء | `river_engine.dart`, `retry_policy.dart` |
| التخزين | Drift/SQLite مشفّر لكل حقل + ترحيل قديم + استرداد | `legacy_migration_service.dart`, `conversation_repository_impl.dart` |
| التنظيم | قائمة محادثات + بحث عنوان/نص + إعادة تسمية + تصدير Markdown + حذف + Pagination | `conversations_screen.dart`, `conversation_search.dart` |
| المرفقات | نص/PDF/صور/صوت/فيديو + OCR عربي + ضغط/إزالة EXIF | `attachment_normalizer.dart`, `tesseract_ocr_adapter.dart` |
| البحث | بحث ويب اختياري عبر Exa + استشهاد [n] + Toast للفشل | `exa_search_adapter.dart`, `web_search_context.dart` |
| الإعدادات | مفتاح/Base URL/تعليمات نظام/ثيم/لغة/حدود سياق/توكنات/حرارة/Seed/Stop | `settings_screen.dart`, `advanced_settings_screen.dart` |
| الخصوصية | Keystore + كود استرداد + منع النسخ الاحتياطي + مفتاح ويب في الذاكرة فقط | `PRIVACY.md`, `secure_key_store.dart` |
| المنصات | Android + Web + macOS + CI | `.github/workflows/ci.yml` |
| الجودة | 1,133 اختبارًا + Analyze + Format + معمارية طبقات | `test/`, `layer_boundaries_test.dart` |
| اللهجات/اللغة | AR/EN + RTL + تنسيق تواريخ | `lib/l10n/` |

### 4.2 ما هو غائب (الفجوة الكبرى)

- **ذاكرة طويلة المدى** قابلة للعرض/التعديل/الحذف.
- **مشاريع/مساحات** بتعليمات وملفات وسياق دائم.
- **بحث دلالي** داخل التاريخ (الحالي نصي فقط) وبحث موحّد (محادثات + ملفات + صور).
- **أدوات/MCP**: لا tool-calling loop، لا موافقات، لا موصلات.
- **Artifacts/Canvas**: لا لوحة جانبية للمخرجات القابلة للتعديل.
- **مفسّر كود** أو توليد ملفات (docx/xlsx/pptx/pdf).
- **توليد صور** أو تحريرها.
- **صوت حواري** (STT موجود لل Dictation فقط، لا TTS ولا مقاطعة).
- **مهام مجدولة** بالمعنى الوكيلي (فقط تذكير يومي محلي).
- **بحث عميق** (خطة → مصادر متعددة → تقرير).
- **مشاركة/روابط/مزامنة** بين الأجهزة.
- **إحصاءات استخدام/تكلفة/توكنز** لكل رسالة.
- **Widgets / Share Target / Quick Settings / إجابة من الإشعار**.
- **تعدد المزودين** (مزود واحد متوافق OpenAI).
- **iOS/Windows/Linux** غير مُثبتة/غير موجودة.
- **Telemetry/Crash/Update check** (اختياري ومحترم للخصوصية).

### 4.3 نقاط التميّز التي يجب حمايتها

1. **لا حساب ولا سيرفر**: أي ميزة جديدة يجب ألا تكسر هذا الوعد افتراضيًا.
2. **التشفير المحلي + كود الاسترداد**: لا تنافس عليه المنتجات السحابية.
3. **العربية/RTL + OCR عربي**: سوق ضخم مهمَل.
4. **BYOK**: المستخدم يتحكم في التكلفة والموديل.
5. **خفّة التطبيق**: لا ازدحام ميزات مثل ChatGPT.

---

## 5) مصفوفة القدرات

الرموز: ✅ موجود ومكتمل نسبيًا، 🟡 جزئي/محدود، — غير موجود.

| القدرة | ChatterBox | ChatGPT | Claude | Gemini | Perplexity | Open WebUI / LibreChat |
|---|---|---|---|---|---|---|
| Streaming + Stop | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Markdown + كود | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Syntax highlighting للكود | — | ✅ | ✅ | ✅ | 🟡 | ✅ |
| نسخ رسالة/محادثة | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Edit/Regenerate | ✅ | ✅ | ✅ | ✅ | 🟡 | ✅ |
| Branch/Fork محادثة | — | ✅ | ✅ | 🟡 | — | ✅ |
| بحث داخل المحادثة | — | ✅ | 🟡 (مدفوع) | ✅ | ✅ | ✅ |
| بحث شامل (محادثات/ملفات/صور) | 🟡 (عنوان/نص) | ✅ | ✅ | ✅ | ✅ | ✅ |
| Pin/Archive | — | ✅ | ✅ | ✅ | ✅ | ✅ |
| مجلدات/مشاريع | — | ✅ | ✅ | ✅ | ✅ (Spaces) | ✅ |
| تعليمات لكل مشروع | — | ✅ | ✅ | ✅ | ✅ | ✅ |
| ذاكرة طويلة المدى | — | ✅ | ✅ | ✅ | ✅ (Brain) | ✅ |
| Incognito/مؤقت | — | 🟡 | ✅ | ✅ | 🟡 | ✅ |
| مرفقات نص/PDF | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Word/Excel/PowerPoint | — | ✅ | ✅ | ✅ | 🟡 | ✅ |
| صور + Vision | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| OCR عربي على الجهاز | ✅ | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 |
| صوت: إدخال/تفريغ | ✅ (خارجي) | ✅ | ✅ | ✅ | ✅ | ✅ |
| صوت حواري (TTS + مقاطعة) | — | ✅ | ✅ | ✅ | 🟡 | 🟡 |
| كاميرا/مشاركة شاشة | — | ✅ | 🟡 | ✅ | 🟡 | — |
| بحث ويب بمصادر | ✅ (Exa) | ✅ | ✅ | ✅ | ✅ | ✅ |
| بحث عميق/تقرير | — | ✅ | ✅ | ✅ | ✅ | 🟡 |
| MCP/Connectors | — | ✅ | ✅ | ✅ | ✅ | ✅ |
| Tool calling + موافقات | — | ✅ | ✅ | ✅ | ✅ | ✅ |
| Code Interpreter | — | ✅ | ✅ | ✅ | ✅ | ✅ |
| Artifacts/Canvas | — | ✅ | ✅ | ✅ | 🟡 | ✅ |
| توليد صور | — | ✅ | ✅ | ✅ | ✅ | ✅ |
| توليد ملفات (docx/xlsx/pptx) | — | ✅ | ✅ | ✅ | ✅ | ✅ |
| مهام مجدولة | — (تذكير فقط) | ✅ | ✅ | ✅ | ✅ | ✅ |
| وكيل متعدد الخطوات | — | ✅ (Work) | ✅ (Cowork) | ✅ (Task) | ✅ (Computer) | ✅ (Agents) |
| مشاركة محادثة/رابط | — | ✅ | ✅ | ✅ | ✅ | ✅ |
| مزامنة بين الأجهزة | — | ✅ | ✅ | ✅ | ✅ | ✅ |
| حسابات/فرق/RBAC | — | ✅ | ✅ | ✅ | ✅ | ✅ |
| تشفير محلي كامل | ✅ | — | — | — | — | 🟡 |
| BYOK | ✅ | — | — | — | — | ✅ |
| عمل بدون حساب | ✅ | — | — | 🟡 | — | ✅ |
| عربي/RTL أصلي | ✅ | 🟡 | 🟡 | 🟡 | 🟡 | 🟡 |
| Widgets/Share Target | — | ✅ | ✅ | ✅ | ✅ | — |
| iOS | 🟡 (غير مُتحقق) | ✅ | ✅ | ✅ | ✅ | — |
| Windows/Linux | — | ✅ | ✅ | ✅ | ✅ | ✅ (ويب) |
| إحصاء توكنز/تكلفة | — | ✅ | 🟡 | 🟡 | 🟡 | ✅ |
| Telemetry/Crash | — | ✅ | ✅ | ✅ | ✅ | ✅ (اختياري) |

---

## 6) تحليل الفجوات حسب المحور (مع الأولويات)

### A. تجربة المحادثة الأساسية — **P0**

هذه ليست «ميزات جديدة» بل إصلاحات تجعل المنتج يبدو مكتملًا.

| # | العنصر | لماذا | الحجم | معيار القبول |
|---|---|---|---|---|
| A1 | **Highlight للكود + زر نسخ داخل البلوك** | كل المنافسين؛ الكود بلا تلوين يبدو خامًا | S | Bloc فيه زر Copy + لغة + تلوين Basic |
| A2 | **بحث داخل المحادثة المفتوحة** مع شريط نتائج وتنقل | المحادثات الطويلة | M | Ctrl+F/أيقونة، تمييز، التالي/السابق |
| A3 | **Pin + Archive + مجلدات بسيطة** | تنظيم أساسي | M | Pin يثبت أعلى القائمة، Archive يخفي |
| A4 | **Branch/Fork من أي رسالة** | تجربة «ماذا لو» | L | Fork ينشئ محادثة جديدة بنسخة السياق |
| A5 | **مكتبة برومبتات** (Presets) | توفير وقت المستخدم | S | CRUD + إدراج من الـ composer |
| A6 | **تعليمات لكل محادثة** (Override) | بديل خفيف للمشاريع | S | حقل في قائمة المحادثة |
| A7 | **عداد توكنز/سياق/تكلفة تقديرية** | شفافية BYOK (ميزة تنافسية) | M | شريط صغير أسفل الـ composer |
| A8 | **معاينة مرفقات أفضل** (PDF/صور/صوت) | تقليل المفاجآت | M | Sheet معاينة + إزالة/استبدال |
| A9 | **Share/Export كملف** (md/pdf/docx) وليس Clipboard فقط | المشاركة | M | Share Intent + ملف |
| A10 | **Undo/Redo في المحرر + مسودات محفوظة** | فقدان النص مؤلم | S | Draft يستعيد بعد الإغلاق |
| A11 | **حالة «غير متصل» + إعادة إرسال** | شبكات الموبايل | M | Queue + Retry |
| A12 | **تحديد نص الرد + اقتباس في سؤال جديد** | تفاعل أساسي | S | Quote يظهر في composer |

### B. المعرفة والتنظيم — **P1**

| # | العنصر | لماذا | الحجم | ملاحظات معمارية |
|---|---|---|---|---|
| B1 | **ذاكرة طويلة المدى** (Topics) | ChatGPT/Claude/Gemini كلهم | L | جدول `memories` (id, category, content, sourceConversationId, updatedAt, pinned) + مراجعة/تعديل/حذف + حقن تلقائي في الطلب |
| B2 | **مشاريع/مساحات** | الحاجة الأولى للمستخدم المتقدم | L | جدول `projects` + `conversation.projectId` + `project_files` + تعليمات مشروع |
| B3 | **بحث دلالي** في التاريخ | البحث النصي لا يكفي | L | Embeddings (مزود أو محلي MiniLM) + sqlite-vec/FTS5 hybrid |
| B4 | **بحث موحّد** (محادثات + ملفات + صور + برومبتات) | parity | M | شاشة بحث واحدة بفلاتر |
| B5 | **Incognito chat** | خصوصية | S | لا يُحفظ ولا يدخل الذاكرة |
| B6 | **استيراد/تصدير أرشيف كامل مشفّر** | نقل الجهاز | M | ZIP مشفّر + كود استرداد |

### C. الأدوات والوكلاء — **P1/P2** (أكبر قفزة)

| # | العنصر | لماذا | الحجم | ملاحظات معمارية |
|---|---|---|---|---|
| C1 | **Tool calling loop** | أساس كل شيء لاحق | XL | توسيع `AiRequest` بـ tools، `AiEvent` بـ tool-call/tool-result، حلقة تنفيذ بحد أقصى، موافقات |
| C2 | **MCP client (HTTP)** | المعيار الفعلي 2026 | L | إعداد سيرفرات، OAuth/PAT، عرض أدوات، تمكين لكل محادثة |
| C3 | **Fetch URL + قراءة صفحة** | مكمّل للبحث | S | Exa contents/جلب HTML → Markdown |
| C4 | **مفسّر كود** | parity | XL | خيارات: Piston API خارجي / WASM Python / سيرفر خاص |
| C5 | **Artifacts panel** | Claude/ChatGPT | L | كشف code fences الطويلة + عارض WebView/HTML + حفظ artifact |
| C6 | **توليد ملفات** (docx/xlsx/pptx/pdf) | مطلوب عمليًا | L | حزم Dart محلية + مشاركة |
| C7 | **توليد صور** | parity | M | مزود BYOK (OpenAI Images/Replicate) + حفظ في الجهاز |
| C8 | **Deep Research** | parity | L | خطة → 5–15 بحث/جلب → تلخيص → تقرير بمصادر |
| C9 | **مهام مجدولة** | parity | L | WorkManager + إشعار + تنفيذ محلي/سحابي اختياري |
| C10 | **وكلاء/مساعدون مخصصون** | GPTs/Gems/Agents | L | Preset = تعليمات + أدوات + ملفات + موديل |
| C11 | **موافقات وأمان الأدوات** | ضرورة | M | لكل أداة: allow once/always/deny + سجل |

### D. الوسائط والصوت — **P1/P2**

| # | العنصر | الحجم | ملاحظات |
|---|---|---|---|
| D1 | **TTS للردود** (تشغيل/إيقاف) | S | flutter_tts + تحديد صوت/سرعة |
| D2 | **وضع محادثة صوتي** (STT→LLM→TTS مع مقاطعة) | L | VAD + barge-in + حالة استماع |
| D3 | **كاميرا مباشرة** | S | image_picker camera |
| D4 | **مشاركة شاشة/صور من تطبيقات أخرى** | M | Share Target + MediaProjection (أندرويد) |
| D5 | **معالجة Word/Excel** | M | docx/xlsx parsers |
| D6 | **تشغيل صوتي للملخصات (Audio Overview)** | L | TTS متعدد الأصوات |

### E. المزامنة والحسابات — **P3 (لاحقًا)**

| # | العنصر | لماذا التأجيل | ملاحظات |
|---|---|---|---|
| E1 | حسابات + مزامنة E2E | يكسر وعد «بدون سيرفر» ويتطلب بنية | خادم + تشفير طرفي + مفاتيح |
| E2 | مشاركة روابط | يحتاج استضافة | رابط عام مشفّر بمفتاح في الـ fragment |
| E3 | فرق/RBAC | ليس جمهور التطبيق الحالي | لاحقًا |
| E4 | Billing/Proxy للمفاتيح | مطلوب فقط لو أصبح SaaS | بديل: proxy اختياري |

### F. المنصات و UX — **P0/P1**

| # | العنصر | الحجم | ملاحظات |
|---|---|---|---|
| F1 | **iOS build + TestFlight** | M | لم يُتحقق بعد؛ ATS/Keychain |
| F2 | **Windows/Linux** | M | Flutter desktop + تثبيت |
| F3 | **Widgets + Quick Settings + Share Target** | M | Android أولًا |
| F4 | **رد من الإشعار** | S | RemoteInput |
| F5 | **Tablet/Fold layout** | M | قائمة جانبية + عمودين |
| F6 | **اختصارات كيبورد (desktop/web)** | S | Ctrl+K, Ctrl+Enter, Esc |
| F7 | **Deep links** (`chatterbox://chat/<id>`) | S | فتح محادثة/مشاركة |
| F8 | **إتاحة كاملة** (TalkBack، تركيز، 200%) | M | تدقيق + اختبارات |
| F9 | **لغات إضافية** (fr/es/tr/ur) | M | ARB + RTL/LLT |
| F10 | **تخصيص الثيم** (accent + كثافة) | S | Tokens |

### G. الثقة والتشغيل — **P0/P1**

| # | العنصر | الحجم | ملاحظات |
|---|---|---|---|
| G1 | **Crash reporting اختياري** | S | Sentry مع opt-in صريح |
| G2 | **Update check** | S | GitHub Releases/Store |
| G3 | **R8/obfuscation** | M | إصلاح Pigeon ثم تفعيل |
| G4 | **نسخ احتياطي مشفّر/استعادة** | M | ملف + كود |
| G5 | **لوحة خصوصية** (ما يُرسل/ما يُحفظ) | S | شفافية |
| G6 | **حدود المعدل UX** | S | عدّاد + Retry-After |
| G7 | **Golden/Perf/A11y CI** | M | ميزانيات أداء |

---

## 7) UI/UX والتوكنز

### 7.1 الوضع الحالي

- **اللون الأساسي:** `#3369FF` (أزرق) مع Material 3.
- **الثيمات:** فاتح/داكن/النظام، وحواف دائرية 12–30.
- **الخط:** افتراضي النظام (Roboto على أندرويد) + monospace للكود.
- **التكوين:** Empty state بثلاثة اقتراحات، Composer عائم، شريط حالة، RTL كامل.

### 7.2 قبائل المنافسين البصرية

| المنتج | الطابع | ما نأخذه |
|---|---|---|
| ChatGPT | محايد شبه أبيض/أسود + لمسات | وضوح التسلسل، قائمة جانبية قوية |
| Claude | كريمي دافئ + مرجاني | دفء المحادثة، Artifacts كلوحة |
| Gemini | أزرق/بنفسجي متدرج | حيوية الاقتراحات، Live |
| Perplexity | تركواز/داكن + بطاقات مصادر | عرض المصادر والثقة |

**لا نأخذ الهوية نفسها** — فقط الأنماط الوظيفية.

### 7.3 توكنز مقترحة (توسيع، لا استبدال)

| Token | قيمة مقترحة | الاستخدام |
|---|---|---|
| `brand.primary` | `#3369FF` (يبقى) | CTA/تحديد |
| `brand.primarySoft` | `#E8EEFF` | خلفيات محددة |
| `surface.warm` | `#FAF8F5` | فاتح دافئ للقراءة الطويلة |
| `surface.ink` | `#0E1116` | داكن |
| `text.secondary` | `#5B6472` / `#A7B0BE` | ثانوي |
| `success` | `#1F9D6B` | نجاح/مصادر موثوقة |
| `warning` | `#D97706` | تحذير |
| `danger` | `#DC2626` | حذف/خطأ |
| Type scale | 12 / 14 / 16 / 20 / 24 / 32 | مع line-height 1.2–1.6 |
| Radius | 8 / 12 / 16 / 24 | بلوكات/بطاقات/أزرار/Sheet |
| Spacing | 4 / 8 / 12 / 16 / 24 / 32 | إيقاع ثابت |
| Motion | 120ms micro / 220ms enter / 320ms sheet | مع Reduced Motion |

### 7.4 تحسينات Flows

1. **Long-press على الرسالة** يفتح Action Bar (نسخ/اقتباس/فرع/تعديل) بدل أزرار دائمة.
2. **بطاقات مصادر** تحت الرد (favicon + عنوان + دومين) بدل روابط نصية.
3. **لوحة Artifact** تنزلق من اليمين على الشاشات الكبيرة، Bottom Sheet على الموبايل.
4. **شريط سياق** أسفل الـ composer: توكنز مستخدمة/الميزانية + تكلفة تقديرية.
5. **حالة البحث** خطوة مرئية (يبحث… → يقرأ 5 مصادر… → يكتب) بدل Spinner صامت.
6. **Empty state ذكي** يقترح بحسب آخر استخدام (لا اقتراحات ثابتة).

---

## 8) المعمارية المقترحة للميزات الكبيرة

### 8.1 الذاكرة

```
memories(id, category, content, source_conversation_id, created_at, updated_at, pinned)
```
- `MemoryRepository` (Drift) + `MemoryExtractor` (بعد كل N رسائل أو يدويًا).
- الحقن: بلوك system قصير «ما نعرفه عن المستخدم» بحد 1–2K توكن.
- شاشة Topics: عرض/تعديل/حذف/إيقاف.
- لا Embeddings في v1 (تكلفة/تعقيد)؛ لاحقًا hybrid.

### 8.2 المشاريع

```
projects(id, name, instructions, color, created_at)
conversations.project_id → nullable
project_files(id, project_id, attachment_id/blob, name, mime, size)
```
- `ProjectContextBuilder` يبني سياقًا من التعليمات + الملفات ذات الصلة (RAG لاحقًا).
- المشروع يظهر كـ Filter في قائمة المحادثات.

### 8.3 Tools/MCP (أكبر تغيير)

- `AiRequest` يحصل على `tools: List<ToolSpec>`.
- `AiEvent` يحصل على `AiToolCall`, `AiToolResult`.
- `ToolLoop` في `chat_turn_runner`: model → tool calls → execute → results → model (حد 8 دورات).
- `ToolRegistry` + `ToolApprovalPolicy`.
- MCP: `McpClient` (Streamable HTTP) + `McpServerConfig` + OAuth.
- واجهة: «أدوات» في الـ composer، لكل أداة موافقة.

### 8.4 Artifacts

- كشف code fences > 15 سطرًا أو `artifact` tag.
- جدول `artifacts(id, conversation_id, message_id, kind, title, content, created_at)`.
- عارض: WebView (HTML/React) أو Markdown/Code viewer.
- حفظ/تصدير/مشاركة.

### 8.5 Code Interpreter

خيارات مرتبة:
1. **Piston API** (سريع، مجاني، بلا تثبيت) — لكن خصوصية أقل.
2. **WASM Python** (Pyodide) داخل WebView — محلي لكن ثقيل.
3. **سيرفر خاص** — أفضل للإنتاج، يكسر «بدون سيرفر».
**التوصية:** Piston اختياري مع تحذير خصوصية، ثم WASM لاحقًا.

### 8.6 الصوت الحواري

- `TtsPort` (flutter_tts) + `VoiceSessionController`.
- VAD بسيط (مستوى الصوت) + barge-in (إيقاف TTS عند الكلام).
- لا realtime duplex في v1؛ Push-to-talk أفضل.

### 8.7 المزامنة (لاحقًا)

- خادم صغير (Supabase/Firebase) + تشفير E2E بمفتاح مشتق من كود الاسترداد.
- لا يرفع نصًا مقروءًا؛ فقط ciphertext + metadata.
- يظل «بدون حساب» ممكنًا عبر «جهاز جديد + كود استرداد + رمز مزامنة».

---

## 9) خارطة الطريق (موجات)

### Wave 0 — تثبيت الأساس (أسبوع 0–1)
- إصلاح R8/Pigeon أو توثيق القيد.
- iOS build + أول TestFlight.
- Crash reporting اختياري + Update check.
- ضبط CI: Golden + A11y + Perf budget.
- **Gate:** بناء iOS + أندرويد أخضر، 0 Analyze، اختبارات ≥ 1,200.

### Wave 1 — P0 Parity (أسبوع 2–7)
- A1 Highlight + Copy code
- A2 بحث داخل المحادثة
- A3 Pin/Archive + مجلدات
- A5 مكتبة برومبتات
- A6 تعليمات لكل محادثة
- A7 عدّاد توكنز/تكلفة
- A8 معاينة مرفقات
- A9 مشاركة/تصدير ملف
- A10 مسودات + Undo
- A11 Offline queue
- A12 اقتباس نص
- F5 Tablet layout + F6 اختصارات
- **Gate:** جلسة استخدام 30 دقيقة دون حاجة لميزة أساسية من منافس.

### Wave 2 — الذاكرة والمعرفة (أسبوع 8–15)
- B1 ذاكرة + Topics
- B2 مشاريع v1 (تعليمات + ملفات بدون RAG)
- B3 بحث دلالي (FTS5 ثم Embeddings)
- B4 بحث موحّد
- B5 Incognito
- C2 MCP client v1 (قراءة أدوات + موافقة)
- C1 Tool loop v1
- **Gate:** «ما قررناه في مشروع X الشهر الماضي» يُسترجَع بدقة.

### Wave 3 — المخرجات والوكلاء (أسبوع 16–26)
- C3 Fetch URL
- C5 Artifacts
- C6 توليد ملفات
- C7 توليد صور
- C8 Deep Research
- D1 TTS + D2 Voice session
- C9 مهام مجدولة
- C10 مساعدون مخصصون
- **Gate:** مهمة «ابحث، لخّص، أنشئ PDF، شاركه» تكتمل داخل التطبيق.

### Wave 4 — التوسع (أسبوع 27+)
- E1 مزامنة E2E
- E2 روابط مشاركة
- E3 فرق/RBAC
- F1 iOS كامل، F2 Windows/Linux
- F3 Widgets/Share Target/Quick Settings
- F9 لغات إضافية
- سوق أدوات/برومبتات

---

## 10) مؤشرات النجاح

| المؤشر | الهدف |
|---|---|
| Activation (أول رد خلال 60 ثانية) | ≥ 80% |
| D7 retention | ≥ 35% |
| محادثات/مستخدم/أسبوع | ≥ 8 |
| استخدام المرفقات | ≥ 30% من المستخدمين |
| استخدام البحث | ≥ 25% |
| P95 زمن أول توكن | ≤ 2.5s (حسب المزود) |
| Crash-free sessions | ≥ 99.5% |
| ميزانية APK | ≤ 60MB arm64 |
| A11y | 0 critical في TalkBack |
| تغطية اختبارات المنطق | ≥ 85% للـ domain |

---

## 11) ما لا ننسخه

- **لا نقلد الهوية البصرية** أو الأيقونات أو الأصوات.
- **لا نضيف Dark Patterns**: لا إشعارات ضغط، لا اشتراك مخفي، لا «استخدام غير محدود» كاذب.
- **لا نلفّق المصادر** أو نعرض تاريخًا غير محدث.
- **لا نخزن مفاتيح مشتركة في العميل** — يظل BYOK أو proxy.
- **لا نجعل التطبيق يعتمد على سيرفر** لميزة أساسية.
- **لا نرسل Telemetry افتراضيًا**؛ opt-in صريح.
- **لا نضيف 20 ميزة سطحية** — كل ميزة يجب أن تكتمل (loading/error/empty/offline/a11y).

---

## 12) المخاطر والقيود

| المخاطرة | الأثر | التخفيف |
|---|---|---|
| اعتماد الميزات على مزود واحد (River) | تعطّل ميزة | طبقة `AiGateway` + تعدد مزودين لاحقًا |
| Tool-calling غير متساوٍ بين الموديلات | فشل الأدوات | كشف القدرات + تعطيل الأزرار غير المدعومة |
| Code Interpreter = تنفيذ كود | أمان | Sandbox + موافقة + لا شبكة افتراضيًا |
| المزامنة تكسر «بدون سيرفر» | ثقة | E2E + اختيارية + بدون حساب إلزامي |
| iOS/desktop يحتاج عملًا حقيقيًا | تأخير | Wave 0 مبكرًا |
| R8 معطّل | حجم/حماية | إصلاح Pigeon أو بديل |
| الذاكرة تُلوّث السياق | جودة | حدود + مراجعة + إيقاف لكل مشروع |
| تكلفة BYOK | فواتير | عدّاد + تحذير + حدود |

---

## 13) الخطوات التالية (اختر واحدة)

1. **ابدأ Wave 1 فورًا**: A1/A2/A5/A6/A7 (أسبوعان) — أعلى أثر بأقل مخاطرة.
2. **ابنِ الذاكرة + المشاريع أولًا** (Wave 2 مبكرًا) — أكبر فرق في الإحساس بأنه «مساعد ذكي».
3. **اجعل Demo فيديو** يوضح: عربي + OCR + بحث Exa + تشفير + استرداد — ثم قرر على أساس ردود الفعل.

> **ملاحظة نطاق:** هذا التقرير قراءة فقط؛ لم يُعدَّل كود التطبيق. الملف نفسه هو المخرج الوحيد.
