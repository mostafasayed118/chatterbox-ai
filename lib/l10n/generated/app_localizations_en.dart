// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'ChatterBox AI';

  @override
  String get onboardingTitle => 'Your AI Assistant';

  @override
  String get onboardingSubtitle =>
      'Using this app, you can ask your questions and receive answers using an artificial intelligence assistant.';

  @override
  String get continueButton => 'Continue';

  @override
  String get cancel => 'Cancel';

  @override
  String get done => 'Done';

  @override
  String get homeTitle => 'ChatterBox AI';

  @override
  String get online => 'Online';

  @override
  String get offline => 'Offline';

  @override
  String get messageHint => 'Write your message here';

  @override
  String get youSaid => 'You said';

  @override
  String get aiSaid => 'AI said';

  @override
  String get errorLabel => 'Error';

  @override
  String get thinking => 'Thinking';

  @override
  String get copyMessage => 'Copy message';

  @override
  String get copiedToClipboard => 'Copied to clipboard';

  @override
  String get sendMessage => 'Send message';

  @override
  String get clearConversation => 'Clear conversation';

  @override
  String get toggleDarkMode => 'Toggle dark mode';

  @override
  String get messageInput => 'Message input';

  @override
  String get emptyTitle => 'Start a conversation';

  @override
  String get emptySubtitle =>
      'Ask anything. Your messages are sent to the AI provider you configured.';

  @override
  String get emptyPromptOne => 'Explain quantum computing simply';

  @override
  String get emptyPromptTwo => 'Write a haiku about autumn';

  @override
  String get emptyPromptThree => 'Draft a polite follow-up email';

  @override
  String get errorUnknown =>
      'Something went wrong while talking to the model. Please try again.';

  @override
  String get errorNotConfigured =>
      'No API key is configured. Add your River AI key in Settings.';

  @override
  String get errorNetwork =>
      'The request could not reach the model. Check your connection and try again.';

  @override
  String get errorUnauthorized =>
      'The API key was rejected. Check it in Settings.';

  @override
  String get errorRateLimited =>
      'Too many requests. Wait a moment and try again.';

  @override
  String get errorInvalidRequest =>
      'The model rejected that request. Try rephrasing it.';

  @override
  String get errorServer =>
      'The model provider is having trouble. Try again shortly.';

  @override
  String get errorReasoningBudget =>
      'The model spent its whole token budget on reasoning and returned no answer. Try again, or pick a different model.';

  @override
  String get retry => 'Retry';

  @override
  String get stopGenerating => 'Stop generating';

  @override
  String get answerTruncated => 'The answer was cut off at the token limit.';

  @override
  String get searchConversations => 'Search chats';

  @override
  String get noSearchResults => 'No matching chats';

  @override
  String get reminderNotificationTitle => 'ChatterBox AI';

  @override
  String get reminderNotificationBody => 'Your daily nudge to chat.';

  @override
  String get apiKeyMissingTitle => 'No API key configured';

  @override
  String get apiKeyMissingBody =>
      'Add your River AI key in Settings to start chatting.';

  @override
  String get modelUnavailable => 'Models unavailable';

  @override
  String get openSettings => 'Open Settings';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsApiKey => 'River AI API key';

  @override
  String get settingsApiKeyConfigured => 'A key is configured';

  @override
  String get settingsApiKeyMissing => 'No key configured';

  @override
  String get settingsSave => 'Save';

  @override
  String get settingsClearKey => 'Remove key';

  @override
  String get settingsBaseUrl => 'Backend base URL';

  @override
  String get settingsBaseUrlHint =>
      'Point this at your own backend proxy for production builds.';

  @override
  String get settingsModel => 'Model';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageArabic => 'Arabic';

  @override
  String get settingsClearChat => 'Clear conversation';

  @override
  String get settingsSecurityNote =>
      'A key stored on a device can be extracted from the app: it is kept in secure storage on this device only. For a store release, point the base URL at a backend proxy that holds the key server-side.';

  @override
  String get conversationsTitle => 'Chats';

  @override
  String get newChat => 'New chat';

  @override
  String get noConversations => 'No conversations yet';

  @override
  String get deleteConversation => 'Delete chat';

  @override
  String get deleteConversationConfirm =>
      'Delete this chat? This cannot be undone.';

  @override
  String get conversationUntitled => 'New chat';

  @override
  String get reminderToggle => 'Daily reminder';

  @override
  String get reminderDescription => 'Get a nudge to chat once a day.';

  @override
  String get reminderTime => 'Reminder time';

  @override
  String get notificationPermissionDenied =>
      'Notifications are blocked. Enable them in the system settings to receive reminders.';

  @override
  String get privacyConsentBody =>
      'Before you start, please read the Privacy Policy. Your messages are sent to the AI provider you configure to answer them.';

  @override
  String get privacyAccept => 'I agree to the Privacy Policy';

  @override
  String get privacyPolicyLink => 'Privacy Policy';
}
