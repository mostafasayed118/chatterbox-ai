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
  String get stopGenerating => 'إيقاف التوليد';

  @override
  String get answerTruncated => 'الإجابة اتقطعت عند حد التوكنز.';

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
  String get settingsModel => 'الموديل';

  @override
  String get settingsTheme => 'المظهر';

  @override
  String get settingsThemeLight => 'فاتح';

  @override
  String get settingsThemeDark => 'داكن';

  @override
  String get settingsLanguage => 'اللغة';

  @override
  String get languageSystem => 'النظام';

  @override
  String get languageEnglish => 'الإنجليزية';

  @override
  String get languageArabic => 'العربية';

  @override
  String get settingsClearChat => 'مسح المحادثة';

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
  String get deleteConversation => 'حذف المحادثة';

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
}
