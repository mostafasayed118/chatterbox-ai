// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appName => 'ChatterBox AI';

  @override
  String get onboardingTitle => 'مساعدك الذكي';

  @override
  String get onboardingSubtitle =>
      'من خلال التطبيق ده تقدر تسأل أسئلتك وتستقبل إجابات من مساعد ذكي اصطناعي.';

  @override
  String get onboardingKeyTitle => 'أضف مفتاح River AI';

  @override
  String get onboardingKeyAction => 'احفظ المفتاح وكمّل';

  @override
  String get onboardingLater => 'لاحقًا';

  @override
  String get onboardingKeyRequired => 'اكتب مفتاح API أو اختار «لاحقًا».';

  @override
  String get onboardingKeyInvalid => 'مفتاح API لازم يبدأ بـ rv_.';

  @override
  String get continueButton => 'متابعة';

  @override
  String get cancel => 'إلغاء';

  @override
  String get done => 'تم';

  @override
  String get homeTitle => 'ChatterBox AI';

  @override
  String get online => 'جاهز';

  @override
  String get offline => 'غير متاح';

  @override
  String get messageHint => 'رسالة';

  @override
  String get youSaid => 'أنت قلت';

  @override
  String get aiSaid => 'المساعد الذكي قال';

  @override
  String get errorLabel => 'خطأ';

  @override
  String get thinking => 'بفكّر';

  @override
  String get copyMessage => 'نسخ الرسالة';

  @override
  String get copiedToClipboard => 'تم النسخ';

  @override
  String get copyFailed => 'تعذّر النسخ إلى الحافظة.';

  @override
  String get sendMessage => 'إرسال الرسالة';

  @override
  String get clearConversation => 'مسح المحادثة';

  @override
  String get messageInput => 'حقل كتابة الرسالة';

  @override
  String get emptyTitle => 'ابدأ محادثة';

  @override
  String get emptySubtitle =>
      'اسأل أي حاجة. رسائلك بتتبعت لمزوّد الذكاء الاصطناعي اللي ضبطته.';

  @override
  String get emptyPromptOne => 'اشرح الحوسبة الكمية ببساطة';

  @override
  String get emptyPromptTwo => 'اكتب هايكو عن الخريف';

  @override
  String get emptyPromptThree => 'اكتب إيميل متابعة مهذب';

  @override
  String get errorUnknown => 'حصل خطأ أثناء التواصل مع الموديل. جرّب تاني.';

  @override
  String get errorNotConfigured =>
      'مفيش مفتاح API مضبوط. ضيف مفتاح River AI من الإعدادات.';

  @override
  String get errorNetwork =>
      'الطلب مش قادر يوصل للموديل. اتأكد من الاتصال وجرّب تاني.';

  @override
  String get errorUnauthorized => 'المفتاح مرفوض. راجعه من الإعدادات.';

  @override
  String get errorRateLimited => 'طلبات كتير أوي. استنى شوية وجرّب تاني.';

  @override
  String get errorInvalidRequest => 'الموديل رفض الطلب ده. جرّب صياغة تانية.';

  @override
  String get errorServer => 'مزوّد الموديل عنده مشكلة. جرّب تاني بعد شوية.';

  @override
  String get errorReasoningBudget =>
      'الموديل استهلك كل ميزانية التوكنز في التفكير ومجعش إجابة. جرّب تاني أو اختار موديل تاني.';

  @override
  String get errorOutOfCredits => 'رصيد حساب River AI خلص. اشحنه وجرّب تاني.';

  @override
  String get errorTimeout => 'الموديل اتأخر في الرد. جرّب تاني.';

  @override
  String get errorContextLength =>
      'المحادثة طويلة أكتر من سعة الموديل. ابدأ محادثة جديدة أو كبّر ميزانية السياق من الإعدادات المتقدمة.';

  @override
  String get errorContentFilter =>
      'الموديل وقف بسبب فلتر أمان. الإجابة الجزئية محفوظة.';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get regenerate => 'إعادة التوليد';

  @override
  String get editMessage => 'تعديل الرسالة';

  @override
  String get stopGenerating => 'إيقاف التوليد';

  @override
  String get answerTruncated => 'الإجابة اتقطعت عند حد التوكنز.';

  @override
  String get imageNotShown => 'الصورة مش معروضة';

  @override
  String get searchConversations => 'ابحث في المحادثات';

  @override
  String get noSearchResults => 'مفيش محادثات مطابقة';

  @override
  String get reminderNotificationTitle => 'ChatterBox AI';

  @override
  String get reminderNotificationBody => 'تذكيرك اليومي بالمحادثة.';

  @override
  String get apiKeyMissingTitle => 'لا يوجد مفتاح API مضبوط';

  @override
  String get apiKeyMissingBody =>
      'ضيف مفتاح River AI من الإعدادات عشان تبدأ المحادثة.';

  @override
  String get modelUnavailable => 'الموديلات غير متاحة';

  @override
  String get openSettings => 'افتح الإعدادات';

  @override
  String get settingsTitle => 'الإعدادات';

  @override
  String get settingsApiKey => 'مفتاح River AI';

  @override
  String get settingsApiKeyConfigured => 'المفتاح متظبط';

  @override
  String get settingsApiKeyMissing => 'لا يوجد مفتاح';

  @override
  String get settingsSave => 'حفظ';

  @override
  String get settingsClearKey => 'حذف المفتاح';

  @override
  String get settingsBaseUrl => 'رابط الخادم';

  @override
  String get settingsBaseUrlHint => 'وجّهه على البروكسي بتاعك في نسخ الإنتاج.';

  @override
  String get settingsBaseUrlInvalid =>
      'اكتب رابط HTTPS صحيح فيه اسم مضيف من غير اسم مستخدم أو استعلام أو جزء إضافي.';

  @override
  String get baseUrlErrorInsecure => 'لازم رابط الخادم يستخدم HTTPS.';

  @override
  String get baseUrlErrorUserInfo => 'شيل اسم المستخدم وكلمة المرور من الرابط.';

  @override
  String get baseUrlErrorMissingHost => 'اكتب اسم المضيف.';

  @override
  String get baseUrlErrorFragment =>
      'شيل الاستعلام أو الجزء الإضافي من الرابط.';

  @override
  String get settingsBaseUrlHostChangedTitle => 'تغيير مزوّد الذكاء الاصطناعي؟';

  @override
  String settingsBaseUrlHostChangedBody(String host) {
    return 'مفتاح API هيتعرض لمزوّد $host. كمّل بس لو واثق في المزوّد ده.';
  }

  @override
  String get settingsBaseUrlHostChangedConfirm => 'استخدم المزوّد ده';

  @override
  String get settingsEnvKeyInUse => 'بيتم استخدام مفتاح مضبوط وقت البناء.';

  @override
  String get settingsSystemPrompt => 'تعليمات مخصصة';

  @override
  String get settingsSystemPromptLabel => 'نص التعليمات';

  @override
  String settingsSystemPromptHelp(int max) {
    return 'بيتبعت في بداية كل طلب قبل رسائلك. الحد الأقصى $max حرف.';
  }

  @override
  String get settingsSystemPromptSave => 'حفظ التعليمات';

  @override
  String get settingsSystemPromptClear => 'مسح التعليمات';

  @override
  String get settingsSystemPromptSaved => 'تم حفظ التعليمات المخصصة';

  @override
  String get settingsSystemPromptCleared => 'تم مسح التعليمات المخصصة';

  @override
  String get settingsModel => 'الموديل';

  @override
  String get modelCapabilityVision => 'الرؤية';

  @override
  String get modelCapabilityReasoning => 'التفكير';

  @override
  String get settingsTheme => 'المظهر';

  @override
  String get settingsThemeLight => 'فاتح';

  @override
  String get settingsThemeDark => 'داكن';

  @override
  String get settingsThemeSystem => 'النظام';

  @override
  String get settingsLanguage => 'اللغة';

  @override
  String get languageSystem => 'النظام';

  @override
  String get languageEnglish => 'الإنجليزية';

  @override
  String get languageArabic => 'العربية';

  @override
  String get settingsClearAllChats => 'مسح كل المحادثات';

  @override
  String get deleteAllChatsConfirmTitle => 'حذف كل المحادثات؟';

  @override
  String get deleteAllChatsConfirmBody =>
      'هيتم حذف كل المحادثات المحفوظة. مش هينفع ترجع تاني.';

  @override
  String get deleteAllChatsConfirm => 'حذف الكل';

  @override
  String get settingsSecurityNote =>
      'المفتاح المحفوظ على الجهاز ممكن يتفك منه: بيحفظ في تخزين آمن على الجهاز ده بس. في نسخ المتجر، وجّه رابط الخادم على بروكسي بيحتفظ بالمفتاح في السيرفر.';

  @override
  String get conversationsTitle => 'المحادثات';

  @override
  String get newChat => 'محادثة جديدة';

  @override
  String get noConversations => 'مفيش محادثات لسه';

  @override
  String get chatLimitReached =>
      'وصلت للحد الأقصى ١٠٠ محادثة. امسح محادثة عشان تبدأ واحدة جديدة.';

  @override
  String chatContextTrimmed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم اختصار السياق الأقدم عشان يناسب الموديل (اتشال $count رسالة).',
      one: 'تم اختصار السياق الأقدم عشان يناسب الموديل.',
    );
    return '$_temp0';
  }

  @override
  String get chatContentFiltered =>
      'الموديل وقف عند فلتر أمان. الإجابة الجزئية محفوظة.';

  @override
  String get chatRetrying => 'الطلب فشل. بيتم إعادة المحاولة تلقائيًا…';

  @override
  String get deleteConversation => 'حذف المحادثة';

  @override
  String get renameConversation => 'إعادة تسمية المحادثة';

  @override
  String get conversationTitleLabel => 'عنوان المحادثة';

  @override
  String get exportConversation => 'تصدير المحادثة';

  @override
  String get deleteConversationConfirm =>
      'تحذف المحادثة دي؟ مش هينفع ترجع تاني.';

  @override
  String get conversationUntitled => 'محادثة جديدة';

  @override
  String get conversationRenamed => 'تمت إعادة تسمية المحادثة';

  @override
  String get conversationDeleted => 'تم حذف المحادثة';

  @override
  String get conversationCleared => 'تم مسح المحادثة';

  @override
  String get messageUpdated => 'تم تحديث الرسالة';

  @override
  String get promptLibrary => 'مكتبة البرومبتات';

  @override
  String get promptLibraryEmpty =>
      'مفيش برومبتات محفوظة لسه. اكتب برومبت في المحرر واحفظه هنا.';

  @override
  String get promptSaveCurrent => 'احفظ النص الحالي';

  @override
  String get promptTitleLabel => 'عنوان البرومبت';

  @override
  String get promptBodyLabel => 'نص البرومبت';

  @override
  String get promptSaved => 'تم حفظ البرومبت';

  @override
  String get promptDeleted => 'تم حذف البرومبت';

  @override
  String get promptUse => 'استخدم البرومبت';

  @override
  String get promptEdit => 'تعديل البرومبت';

  @override
  String get promptDelete => 'حذف البرومبت';

  @override
  String get promptNeedText => 'اكتب حاجة في المحرر الأول.';

  @override
  String get copyCode => 'نسخ الكود';

  @override
  String get usageContext => 'السياق';

  @override
  String get usageReply => 'الرد';

  @override
  String get usageDetailsTitle => 'استخدام التوكنز';

  @override
  String get usageDetailsPrompt => 'توكنز الطلب';

  @override
  String get usageDetailsCompletion => 'توكنز الرد';

  @override
  String get usageDetailsBudget => 'ميزانية السياق';

  @override
  String get usageUnavailable => 'المزوّد مبيبلّغش عن الاستخدام.';

  @override
  String get usageReported => 'أرقام المزوّد لآخر طلب.';

  @override
  String get searchInChat => 'ابحث في المحادثة';

  @override
  String get searchInChatHint => 'ابحث في الرسائل';

  @override
  String get searchNoMatches => 'مفيش نتائج في الرسائل المحمّلة.';

  @override
  String get searchMatches => 'نتيجة';

  @override
  String get searchLoadedOnly => 'بيتم البحث في الجزء المحمّل من المحادثة بس.';

  @override
  String get moreActions => 'إجراءات إضافية';

  @override
  String get chatInstructions => 'تعليمات المحادثة';

  @override
  String get chatInstructionsHint => 'اكتب للموديل يجاوب إزاي في المحادثة دي…';

  @override
  String get chatInstructionsHelp =>
      'التعليمات دي بتخص المحادثة دي بس، وبتتطبق بعد تعليماتك العامة.';

  @override
  String get chatInstructionsSaved => 'تم حفظ تعليمات المحادثة';

  @override
  String get chatInstructionsCleared => 'تم مسح تعليمات المحادثة';

  @override
  String get chatInstructionsClear => 'امسح التعليمات';

  @override
  String get webSearch => 'بحث الويب';

  @override
  String get webSearchNeedsKey =>
      'ضيف مفتاح Exa من الإعدادات عشان تستخدم بحث الويب.';

  @override
  String get webSearchSettingsTitle => 'بحث الويب';

  @override
  String get webSearchSettingsSubtitle =>
      'الردود تقدر تستشهد بنتائج حديثة من الويب. اعمل مفتاح Exa API من exa.ai والصقه هنا.';

  @override
  String get webSearchKeyLabel => 'مفتاح Exa API';

  @override
  String get webSearchKeyConfigured => 'مفتاح البحث متظبط';

  @override
  String get webSearchKeyMissing => 'مفيش مفتاح بحث';

  @override
  String get webSearchKeySaved => 'تم حفظ مفتاح البحث';

  @override
  String get webSearchKeyRemoved => 'تم حذف مفتاح البحث';

  @override
  String get webSearchFailed =>
      'تعذّر البحث في الويب؛ تم إرسال رسالتك بدون نتائج.';

  @override
  String get webSearchEmpty => 'مفيش نتائج بحث؛ تم إرسال رسالتك بدونها.';

  @override
  String get reminderToggle => 'تذكير يومي';

  @override
  String get reminderDescription => 'تذكير بسيط يفتحلك الشات مرة كل يوم.';

  @override
  String get reminderTime => 'وقت التذكير';

  @override
  String get notificationPermissionDenied =>
      'الإشعارات متوقفة. فعّلها من إعدادات النظام عشان توصلك التذكيرات.';

  @override
  String get privacyConsentBody =>
      'قبل ما تبدأ، اقرأ سياسة الخصوصية. رسائلك بتتبعت لمزوّد الذكاء الاصطناعي اللي تضبطه عشان يجاوب عليها.';

  @override
  String get privacyAccept => 'أوافق على سياسة الخصوصية';

  @override
  String get privacyPolicyLink => 'سياسة الخصوصية';

  @override
  String get privacyPolicyLocation => 'اقرأ السياسة الكاملة على:';

  @override
  String get settingsKeyStorageFailed =>
      'مش قادرين نخزّن المفتاح بشكل آمن على الجهاز ده. هيتستخدم في الجلسة الحالية بس.';

  @override
  String get settingsEncryptionMigrationFailed =>
      'بعض المحادثات المحفوظة لم يتم تشفيرها. جرّب تاني لتأمينها.';

  @override
  String get notificationsUnsupported => 'التذكيرات مش متاحة على النظام ده.';

  @override
  String get clearConversationConfirmTitle => 'مسح المحادثة دي؟';

  @override
  String get clearConversationConfirmBody =>
      'هيتم مسح رسائل المحادثة دي. مش هينفع ترجع تاني.';

  @override
  String get persistenceFailed => 'تعذر حفظ التغييرات. جرّب تاني.';

  @override
  String get settingsSaved => 'تم الحفظ';

  @override
  String get settingsSavedForSession => 'تم الحفظ لهذه الجلسة';

  @override
  String get generatingInAnotherChat => 'بيخلص رد في محادثة تانية…';

  @override
  String get reminderUpdateFailed => 'تعذر تحديث التذكير. جرّب تاني.';

  @override
  String get startupErrorTitle => 'تعذر تشغيل التطبيق';

  @override
  String get startupErrorBody =>
      'بياناتك المحفوظة سليمة على الجهاز. حاول تاني للمتابعة.';

  @override
  String get recoveryCodeTitle => 'احفظ كود الاسترداد';

  @override
  String get recoveryCodeBody =>
      'الكود ده بيتستخدم مرة واحدة لاسترجاع محادثاتك المشفرة لو مفتاح الجهاز ضاع. اكتبه واحفظه في مكان آمن. مش هنعرضه تاني.';

  @override
  String get recoveryCodeCopy => 'نسخ الكود';

  @override
  String get recoveryCodeCopied => 'تم النسخ';

  @override
  String get recoveryCodeSaved => 'حفظته';

  @override
  String get recoveryCodeSkip => 'تخطي دلوقتي';

  @override
  String get recoveryCodeSkipWarning =>
      'من غير كود استرداد، لو مفتاح الجهاز ضاع مش هينفع ترجّع محادثاتك المحفوظة.';

  @override
  String get recoveryCodeUse => 'استخدم كود الاسترداد';

  @override
  String get recoveryCodeEnterTitle => 'اكتب كود الاسترداد';

  @override
  String get recoveryCodeInvalid => 'الكود مش مطابق. راجعه وجرّب تاني.';

  @override
  String get settingsRecovery => 'استرداد المحادثات';

  @override
  String get settingsRecoverySetUp => 'إعداد كود الاسترداد';

  @override
  String get settingsRecoveryConfigured => 'كود الاسترداد متظبط';

  @override
  String get settingsRecoveryRegenerate => 'استبدال كود الاسترداد';

  @override
  String get webSetupTitle => 'شفّر محادثاتك';

  @override
  String get webSetupBody =>
      'اختار كلمة مرور لتشفير المحادثات المحفوظة في المتصفح ده. كلمة المرور مش بتتخزن، والمفتاح بيفضل في الذاكرة للزيارة دي بس.';

  @override
  String get webPassphrase => 'كلمة المرور';

  @override
  String get webPassphraseConfirm => 'تأكيد كلمة المرور';

  @override
  String get webPassphraseTooShort => 'استخدم ٨ حروف على الأقل.';

  @override
  String get webPassphraseMismatch => 'كلمتا المرور مش متطابقتين.';

  @override
  String get webSetupAction => 'شفّر وكمّل';

  @override
  String get webUnlockTitle => 'افتح محادثاتك';

  @override
  String get webUnlockBody =>
      'اكتب كلمة المرور عشان نفك تشفير المحادثات المحفوظة في المتصفح ده.';

  @override
  String get webUnlockAction => 'فتح';

  @override
  String get webWrongPassphrase => 'كلمة المرور مش صح. جرّب تاني.';

  @override
  String get webSessionOnly => 'كمّل من غير حفظ';

  @override
  String get webSessionOnlyWarning =>
      'محادثات الجلسة دي مش هتتحفظ. المحادثات المشفرة الموجودة هتفضل زي ما هي وهتحتاج كلمة المرور أو كود الاسترداد المرة الجاية. باقي إعدادات التطبيق ممكن تتحفظ.';

  @override
  String get webRecoveredSetPassphrase =>
      'كود الاسترداد مقبول. اختار كلمة مرور جديدة.';

  @override
  String get webResetHistory => 'مسح المحادثات المشفرة';

  @override
  String get webEncryptionConflict =>
      'المتصفح ده فيه محادثات مشفرة بالفعل. افتحها بكود الاسترداد أو امسحها.';

  @override
  String get advancedSettingsTitle => 'إعدادات متقدمة';

  @override
  String get advancedSettingsSubtitle =>
      'السياق والتوليد والشبكة وحدود الإدخال';

  @override
  String get advancedContextSection => 'السياق';

  @override
  String get advancedContextPolicy => 'سياسة السياق';

  @override
  String get advancedContextPolicyHelp =>
      'تلقائي يحتفظ باللي يناسب الميزانية. الكل يبعت المحادثة كاملة. مخصص يستخدم الميزانية اللي تحت.';

  @override
  String get advancedContextPolicyAuto => 'تلقائي';

  @override
  String get advancedContextPolicyFull => 'الكل';

  @override
  String get advancedContextPolicyCustom => 'مخصص';

  @override
  String get advancedContextBudget => 'ميزانية السياق (توكن)';

  @override
  String get advancedGenerationSection => 'التوليد';

  @override
  String get advancedMaxTokens => 'أقصى توكنز للإجابة';

  @override
  String get advancedTemperature => 'الحرارة';

  @override
  String get advancedTemperatureHelp =>
      'من 0 لـ 2. سيبها فاضية لافتراضي المزوّد.';

  @override
  String get advancedTopP => 'Top P';

  @override
  String get advancedTopPHelp => 'من 0 لـ 1. سيبها فاضية لافتراضي المزوّد.';

  @override
  String get advancedSeed => 'Seed';

  @override
  String get advancedSeedHelp => 'سيبها فاضية لاختيار عشوائي.';

  @override
  String get advancedStop => 'تسلسلات الإيقاف';

  @override
  String get advancedStopHelp => 'كل واحد في سطر، بحد أقصى 4.';

  @override
  String get advancedTooManyStop => 'استخدم 4 تسلسلات إيقاف كحد أقصى.';

  @override
  String get advancedNetworkSection => 'الشبكة';

  @override
  String get advancedTimeout => 'مهلة الطلب (ثانية)';

  @override
  String get advancedTimeoutHelp => '0 يلغي المهلة. غير كده من 30 لـ 1800.';

  @override
  String get advancedRetries => 'محاولات إعادة الإرسال';

  @override
  String get advancedRetriesHelp => 'من 0 لـ 5 محاولات تلقائية بعد فشل الطلب.';

  @override
  String get advancedInputSection => 'الإدخال';

  @override
  String get advancedMaxInput => 'أقصى حروف للرسالة';

  @override
  String get advancedSystemPromptMax => 'أقصى حروف لتعليمات النظام';

  @override
  String get advancedDisplaySection => 'العرض';

  @override
  String get advancedShowTrimNotice => 'إظهار تنبيه لما يتم اختصار سياق قديم';

  @override
  String get advancedSave => 'حفظ';

  @override
  String get advancedSaving => 'جاري الحفظ…';

  @override
  String get advancedSaved => 'تم حفظ الإعدادات المتقدمة.';

  @override
  String get advancedSaveFailed => 'مش قادر أحفظ الإعدادات المتقدمة.';

  @override
  String get advancedReset => 'رجوع للافتراضي';

  @override
  String get advancedResetDone => 'تم رجوع الإعدادات المتقدمة للافتراضي.';

  @override
  String get advancedInvalidNumber => 'اكتب رقم صحيح.';

  @override
  String advancedOutOfRange(String min, String max) {
    return 'اكتب قيمة بين $min و $max.';
  }

  @override
  String get advancedLoadFailed => 'مش قادر أحمّل الإعدادات المتقدمة.';

  @override
  String get advancedAttachmentsSection => 'المرفقات';

  @override
  String get advancedAttachmentsPerMessage => 'أقصى عدد مرفقات في الرسالة';

  @override
  String get advancedMaxAttachmentMb => 'أقصى حجم للمرفق (ميجابايت)';

  @override
  String get advancedTotalAttachmentMb => 'أقصى مجموع للرسالة (ميجابايت)';

  @override
  String get advancedTextFileMb => 'أقصى حجم لملف نصي (ميجابايت)';

  @override
  String get advancedPdfOcrPages => 'صفحات PDF اللي تتحول لصورة لما النص ناقص';

  @override
  String get advancedImageMaxDimension => 'أقصى بُعد للصورة (بكسل)';

  @override
  String get advancedTranscriptionModel => 'موديل تحويل الصوت لنص';

  @override
  String get advancedTranscriptionLanguage => 'كود لغة تحويل الصوت';

  @override
  String get advancedVideoFrames => 'عدد فريمات الفيديو لكل مرفق';

  @override
  String get attachFile => 'إرفاق ملف';

  @override
  String get attachPhoto => 'صورة';

  @override
  String get attachFromFiles => 'ملف';

  @override
  String get attachmentsUnavailable => 'المرفقات مش متاحة على المنصة دي.';

  @override
  String get attachmentNormalizing => 'بيتجهز…';

  @override
  String get attachmentReady => 'جاهز';

  @override
  String get attachmentDescribed => 'متوصّف للموديل ده';

  @override
  String get attachmentFailed => 'مش قادر أجهز الملف ده.';

  @override
  String get attachmentUnsupported => 'نوع الملف ده مش مدعوم.';

  @override
  String get attachmentTooLarge => 'الملف أكبر من الحد المسموح.';

  @override
  String get attachmentTooMany => 'عدد المرفقات أكبر من الحد للرسالة الواحدة.';

  @override
  String get attachmentTotalTooLarge =>
      'مجموع المرفقات أكبر من الحد للرسالة الواحدة.';

  @override
  String get attachmentEmptyPdf => 'ملف PDF مفيهوش نص.';

  @override
  String get attachmentProvenanceVision => 'متوصّف';

  @override
  String get attachmentProvenanceOcr => 'OCR';

  @override
  String get attachmentProvenanceTranscript => 'نص محوّل';

  @override
  String get attachmentProvenanceFrames => 'صفحات';

  @override
  String get attachmentRemove => 'إزالة المرفق';

  @override
  String get voiceStart => 'إدخال صوتي';

  @override
  String get voiceStop => 'إيقاف الإملاء';

  @override
  String get voiceUnavailable => 'الإدخال الصوتي مش متاح على المنصة دي.';

  @override
  String get voicePermissionDenied =>
      'صلاحية الميكروفون أو التعرف على الكلام مرفوضة.';
}
