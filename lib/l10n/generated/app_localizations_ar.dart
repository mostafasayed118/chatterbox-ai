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
  String get online => 'متصل';

  @override
  String get offline => 'غير متصل';

  @override
  String get messageHint => 'اكتب رسالتك هنا';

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
  String get toggleDarkMode => 'تبديل الوضع الليلي';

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
      'الطلب مفيش يوصل للموديل. اتأكد من الاتصال وجرّب تاني.';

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
  String get settingsApiKeyConfigured => 'تم إعداد مفتاح';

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
  String get settingsMaxTokens => 'حد طول الإجابة';

  @override
  String get settingsMaxTokensHelp =>
      'أقصى عدد رموز ممكن الموديل يرجعها في إجابة واحدة. الحدود الأعلى بتسمح بردود أطول.';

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
      'سيتم حذف كل المحادثات المحفوظة. لا يمكن التراجع عن ذلك.';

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
  String get noConversations => 'لا توجد محادثات بعد';

  @override
  String get chatLimitReached =>
      'وصلت للحد الأقصى ١٠٠ محادثة. امسح محادثة عشان تبدأ واحدة جديدة.';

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
  String get reminderToggle => 'تذكير يومي';

  @override
  String get reminderDescription => 'استلم تذكير تجي تحكي مرة في اليوم.';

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
  String get privacyPolicyLocation =>
      'السياسة الكاملة موجودة مع سورس التطبيق في ملف PRIVACY.md.';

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
}
