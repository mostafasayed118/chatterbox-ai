import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ar'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'ChatterBox AI'**
  String get appName;

  /// No description provided for @onboardingTitle.
  ///
  /// In en, this message translates to:
  /// **'Your AI Assistant'**
  String get onboardingTitle;

  /// No description provided for @onboardingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Using this app, you can ask your questions and receive answers using an artificial intelligence assistant.'**
  String get onboardingSubtitle;

  /// No description provided for @continueButton.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueButton;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @homeTitle.
  ///
  /// In en, this message translates to:
  /// **'ChatterBox AI'**
  String get homeTitle;

  /// No description provided for @online.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get online;

  /// No description provided for @offline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get offline;

  /// No description provided for @messageHint.
  ///
  /// In en, this message translates to:
  /// **'Write your message here'**
  String get messageHint;

  /// No description provided for @youSaid.
  ///
  /// In en, this message translates to:
  /// **'You said'**
  String get youSaid;

  /// No description provided for @aiSaid.
  ///
  /// In en, this message translates to:
  /// **'AI said'**
  String get aiSaid;

  /// No description provided for @errorLabel.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get errorLabel;

  /// No description provided for @thinking.
  ///
  /// In en, this message translates to:
  /// **'Thinking'**
  String get thinking;

  /// No description provided for @copyMessage.
  ///
  /// In en, this message translates to:
  /// **'Copy message'**
  String get copyMessage;

  /// No description provided for @copiedToClipboard.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get copiedToClipboard;

  /// No description provided for @sendMessage.
  ///
  /// In en, this message translates to:
  /// **'Send message'**
  String get sendMessage;

  /// No description provided for @clearConversation.
  ///
  /// In en, this message translates to:
  /// **'Clear conversation'**
  String get clearConversation;

  /// No description provided for @toggleDarkMode.
  ///
  /// In en, this message translates to:
  /// **'Toggle dark mode'**
  String get toggleDarkMode;

  /// No description provided for @messageInput.
  ///
  /// In en, this message translates to:
  /// **'Message input'**
  String get messageInput;

  /// No description provided for @emptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Start a conversation'**
  String get emptyTitle;

  /// No description provided for @emptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ask anything. Your messages are sent to the AI provider you configured.'**
  String get emptySubtitle;

  /// No description provided for @emptyPromptOne.
  ///
  /// In en, this message translates to:
  /// **'Explain quantum computing simply'**
  String get emptyPromptOne;

  /// No description provided for @emptyPromptTwo.
  ///
  /// In en, this message translates to:
  /// **'Write a haiku about autumn'**
  String get emptyPromptTwo;

  /// No description provided for @emptyPromptThree.
  ///
  /// In en, this message translates to:
  /// **'Draft a polite follow-up email'**
  String get emptyPromptThree;

  /// No description provided for @errorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong while talking to the model. Please try again.'**
  String get errorUnknown;

  /// No description provided for @errorNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'No API key is configured. Add your River AI key in Settings.'**
  String get errorNotConfigured;

  /// No description provided for @errorNetwork.
  ///
  /// In en, this message translates to:
  /// **'The request could not reach the model. Check your connection and try again.'**
  String get errorNetwork;

  /// No description provided for @errorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'The API key was rejected. Check it in Settings.'**
  String get errorUnauthorized;

  /// No description provided for @errorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get errorRateLimited;

  /// No description provided for @errorInvalidRequest.
  ///
  /// In en, this message translates to:
  /// **'The model rejected that request. Try rephrasing it.'**
  String get errorInvalidRequest;

  /// No description provided for @errorServer.
  ///
  /// In en, this message translates to:
  /// **'The model provider is having trouble. Try again shortly.'**
  String get errorServer;

  /// No description provided for @errorReasoningBudget.
  ///
  /// In en, this message translates to:
  /// **'The model spent its whole token budget on reasoning and returned no answer. Try again, or pick a different model.'**
  String get errorReasoningBudget;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @stopGenerating.
  ///
  /// In en, this message translates to:
  /// **'Stop generating'**
  String get stopGenerating;

  /// No description provided for @answerTruncated.
  ///
  /// In en, this message translates to:
  /// **'The answer was cut off at the token limit.'**
  String get answerTruncated;

  /// No description provided for @imageNotShown.
  ///
  /// In en, this message translates to:
  /// **'Image not shown'**
  String get imageNotShown;

  /// No description provided for @searchConversations.
  ///
  /// In en, this message translates to:
  /// **'Search chats'**
  String get searchConversations;

  /// No description provided for @noSearchResults.
  ///
  /// In en, this message translates to:
  /// **'No matching chats'**
  String get noSearchResults;

  /// No description provided for @reminderNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'ChatterBox AI'**
  String get reminderNotificationTitle;

  /// No description provided for @reminderNotificationBody.
  ///
  /// In en, this message translates to:
  /// **'Your daily nudge to chat.'**
  String get reminderNotificationBody;

  /// No description provided for @apiKeyMissingTitle.
  ///
  /// In en, this message translates to:
  /// **'No API key configured'**
  String get apiKeyMissingTitle;

  /// No description provided for @apiKeyMissingBody.
  ///
  /// In en, this message translates to:
  /// **'Add your River AI key in Settings to start chatting.'**
  String get apiKeyMissingBody;

  /// No description provided for @modelUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Models unavailable'**
  String get modelUnavailable;

  /// No description provided for @openSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get openSettings;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsApiKey.
  ///
  /// In en, this message translates to:
  /// **'River AI API key'**
  String get settingsApiKey;

  /// No description provided for @settingsApiKeyConfigured.
  ///
  /// In en, this message translates to:
  /// **'A key is configured'**
  String get settingsApiKeyConfigured;

  /// No description provided for @settingsApiKeyMissing.
  ///
  /// In en, this message translates to:
  /// **'No key configured'**
  String get settingsApiKeyMissing;

  /// No description provided for @settingsSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get settingsSave;

  /// No description provided for @settingsClearKey.
  ///
  /// In en, this message translates to:
  /// **'Remove key'**
  String get settingsClearKey;

  /// No description provided for @settingsBaseUrl.
  ///
  /// In en, this message translates to:
  /// **'Backend base URL'**
  String get settingsBaseUrl;

  /// No description provided for @settingsBaseUrlHint.
  ///
  /// In en, this message translates to:
  /// **'Point this at your own backend proxy for production builds.'**
  String get settingsBaseUrlHint;

  /// No description provided for @settingsBaseUrlInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid HTTPS URL with a host and no username, query or fragment.'**
  String get settingsBaseUrlInvalid;

  /// No description provided for @baseUrlErrorInsecure.
  ///
  /// In en, this message translates to:
  /// **'The base URL must use HTTPS.'**
  String get baseUrlErrorInsecure;

  /// No description provided for @baseUrlErrorUserInfo.
  ///
  /// In en, this message translates to:
  /// **'Remove the username/password from the URL.'**
  String get baseUrlErrorUserInfo;

  /// No description provided for @baseUrlErrorMissingHost.
  ///
  /// In en, this message translates to:
  /// **'Enter a host name.'**
  String get baseUrlErrorMissingHost;

  /// No description provided for @baseUrlErrorFragment.
  ///
  /// In en, this message translates to:
  /// **'Remove the query/fragment from the URL.'**
  String get baseUrlErrorFragment;

  /// No description provided for @settingsBaseUrlHostChangedTitle.
  ///
  /// In en, this message translates to:
  /// **'Change AI provider?'**
  String get settingsBaseUrlHostChangedTitle;

  /// No description provided for @settingsBaseUrlHostChangedBody.
  ///
  /// In en, this message translates to:
  /// **'The API key will be sent to {host}. Only continue if you trust this provider.'**
  String settingsBaseUrlHostChangedBody(String host);

  /// No description provided for @settingsBaseUrlHostChangedConfirm.
  ///
  /// In en, this message translates to:
  /// **'Use this provider'**
  String get settingsBaseUrlHostChangedConfirm;

  /// No description provided for @settingsEnvKeyInUse.
  ///
  /// In en, this message translates to:
  /// **'A build-time key is in use.'**
  String get settingsEnvKeyInUse;

  /// No description provided for @settingsModel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get settingsModel;

  /// No description provided for @modelCapabilityVision.
  ///
  /// In en, this message translates to:
  /// **'Vision'**
  String get modelCapabilityVision;

  /// No description provided for @modelCapabilityReasoning.
  ///
  /// In en, this message translates to:
  /// **'Reasoning'**
  String get modelCapabilityReasoning;

  /// No description provided for @settingsTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsTheme;

  /// No description provided for @settingsThemeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeDark;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsThemeSystem;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageArabic.
  ///
  /// In en, this message translates to:
  /// **'Arabic'**
  String get languageArabic;

  /// No description provided for @settingsClearAllChats.
  ///
  /// In en, this message translates to:
  /// **'Clear all chats'**
  String get settingsClearAllChats;

  /// No description provided for @deleteAllChatsConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete all chats?'**
  String get deleteAllChatsConfirmTitle;

  /// No description provided for @deleteAllChatsConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This deletes every saved conversation. This cannot be undone.'**
  String get deleteAllChatsConfirmBody;

  /// No description provided for @deleteAllChatsConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete all'**
  String get deleteAllChatsConfirm;

  /// No description provided for @settingsSecurityNote.
  ///
  /// In en, this message translates to:
  /// **'A key stored on a device can be extracted from the app: it is kept in secure storage on this device only. For a store release, point the base URL at a backend proxy that holds the key server-side.'**
  String get settingsSecurityNote;

  /// No description provided for @conversationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Chats'**
  String get conversationsTitle;

  /// No description provided for @newChat.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get newChat;

  /// No description provided for @noConversations.
  ///
  /// In en, this message translates to:
  /// **'No conversations yet'**
  String get noConversations;

  /// No description provided for @chatLimitReached.
  ///
  /// In en, this message translates to:
  /// **'You have reached the 100-chat limit. Delete a chat to start a new one.'**
  String get chatLimitReached;

  /// No description provided for @deleteConversation.
  ///
  /// In en, this message translates to:
  /// **'Delete chat'**
  String get deleteConversation;

  /// No description provided for @deleteConversationConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this chat? This cannot be undone.'**
  String get deleteConversationConfirm;

  /// No description provided for @conversationUntitled.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get conversationUntitled;

  /// No description provided for @reminderToggle.
  ///
  /// In en, this message translates to:
  /// **'Daily reminder'**
  String get reminderToggle;

  /// No description provided for @reminderDescription.
  ///
  /// In en, this message translates to:
  /// **'Get a nudge to chat once a day.'**
  String get reminderDescription;

  /// No description provided for @reminderTime.
  ///
  /// In en, this message translates to:
  /// **'Reminder time'**
  String get reminderTime;

  /// No description provided for @notificationPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Notifications are blocked. Enable them in the system settings to receive reminders.'**
  String get notificationPermissionDenied;

  /// No description provided for @privacyConsentBody.
  ///
  /// In en, this message translates to:
  /// **'Before you start, please read the Privacy Policy. Your messages are sent to the AI provider you configure to answer them.'**
  String get privacyConsentBody;

  /// No description provided for @privacyAccept.
  ///
  /// In en, this message translates to:
  /// **'I agree to the Privacy Policy'**
  String get privacyAccept;

  /// No description provided for @privacyPolicyLink.
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get privacyPolicyLink;

  /// No description provided for @privacyPolicyLocation.
  ///
  /// In en, this message translates to:
  /// **'The full policy ships with the app source as PRIVACY.md.'**
  String get privacyPolicyLocation;

  /// No description provided for @settingsKeyStorageFailed.
  ///
  /// In en, this message translates to:
  /// **'The key could not be stored securely on this device. It will be used only for this session.'**
  String get settingsKeyStorageFailed;

  /// No description provided for @notificationsUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Reminders are not available on this platform.'**
  String get notificationsUnsupported;

  /// No description provided for @clearConversationConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear this conversation?'**
  String get clearConversationConfirmTitle;

  /// No description provided for @clearConversationConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This deletes the messages in this chat. This cannot be undone.'**
  String get clearConversationConfirmBody;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
