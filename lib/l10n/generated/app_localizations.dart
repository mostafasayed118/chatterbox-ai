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

  /// No description provided for @onboardingKeyTitle.
  ///
  /// In en, this message translates to:
  /// **'Add your River AI key'**
  String get onboardingKeyTitle;

  /// No description provided for @onboardingKeyAction.
  ///
  /// In en, this message translates to:
  /// **'Save key and continue'**
  String get onboardingKeyAction;

  /// No description provided for @onboardingLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get onboardingLater;

  /// No description provided for @onboardingKeyRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your API key, or choose Later.'**
  String get onboardingKeyRequired;

  /// No description provided for @onboardingKeyInvalid.
  ///
  /// In en, this message translates to:
  /// **'The API key should start with rv_.'**
  String get onboardingKeyInvalid;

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
  /// **'Ready'**
  String get online;

  /// No description provided for @offline.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get offline;

  /// No description provided for @messageHint.
  ///
  /// In en, this message translates to:
  /// **'Message'**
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

  /// No description provided for @copyFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t copy to the clipboard.'**
  String get copyFailed;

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
  /// **'Explain quantum computing'**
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

  /// No description provided for @errorOutOfCredits.
  ///
  /// In en, this message translates to:
  /// **'The River AI account has no remaining credit. Top it up and try again.'**
  String get errorOutOfCredits;

  /// No description provided for @errorTimeout.
  ///
  /// In en, this message translates to:
  /// **'The model took too long to answer. Try again.'**
  String get errorTimeout;

  /// No description provided for @errorContextLength.
  ///
  /// In en, this message translates to:
  /// **'The conversation is too long for this model. Start a new chat or raise the context budget in Advanced settings.'**
  String get errorContextLength;

  /// No description provided for @errorContentFilter.
  ///
  /// In en, this message translates to:
  /// **'The model stopped because of a safety filter. The partial answer is kept.'**
  String get errorContentFilter;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @regenerate.
  ///
  /// In en, this message translates to:
  /// **'Regenerate'**
  String get regenerate;

  /// No description provided for @editMessage.
  ///
  /// In en, this message translates to:
  /// **'Edit message'**
  String get editMessage;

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

  /// No description provided for @settingsSystemPrompt.
  ///
  /// In en, this message translates to:
  /// **'Custom instructions'**
  String get settingsSystemPrompt;

  /// No description provided for @settingsSystemPromptLabel.
  ///
  /// In en, this message translates to:
  /// **'System prompt'**
  String get settingsSystemPromptLabel;

  /// No description provided for @settingsSystemPromptHelp.
  ///
  /// In en, this message translates to:
  /// **'Sent at the start of every request, before your messages. Maximum {max} characters.'**
  String settingsSystemPromptHelp(int max);

  /// No description provided for @settingsSystemPromptSave.
  ///
  /// In en, this message translates to:
  /// **'Save prompt'**
  String get settingsSystemPromptSave;

  /// No description provided for @settingsSystemPromptClear.
  ///
  /// In en, this message translates to:
  /// **'Clear prompt'**
  String get settingsSystemPromptClear;

  /// No description provided for @settingsSystemPromptSaved.
  ///
  /// In en, this message translates to:
  /// **'Custom instructions saved'**
  String get settingsSystemPromptSaved;

  /// No description provided for @settingsSystemPromptCleared.
  ///
  /// In en, this message translates to:
  /// **'Custom instructions cleared'**
  String get settingsSystemPromptCleared;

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

  /// No description provided for @chatContextTrimmed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Older context was trimmed to fit the model.} other{Older context was trimmed to fit the model ({count} messages dropped).}}'**
  String chatContextTrimmed(int count);

  /// No description provided for @chatContentFiltered.
  ///
  /// In en, this message translates to:
  /// **'The model stopped at a safety filter. The partial answer is kept.'**
  String get chatContentFiltered;

  /// No description provided for @chatRetrying.
  ///
  /// In en, this message translates to:
  /// **'The request failed. Retrying automatically…'**
  String get chatRetrying;

  /// No description provided for @deleteConversation.
  ///
  /// In en, this message translates to:
  /// **'Delete chat'**
  String get deleteConversation;

  /// No description provided for @renameConversation.
  ///
  /// In en, this message translates to:
  /// **'Rename chat'**
  String get renameConversation;

  /// No description provided for @conversationTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Chat title'**
  String get conversationTitleLabel;

  /// No description provided for @exportConversation.
  ///
  /// In en, this message translates to:
  /// **'Export chat'**
  String get exportConversation;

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

  /// No description provided for @conversationRenamed.
  ///
  /// In en, this message translates to:
  /// **'Chat renamed'**
  String get conversationRenamed;

  /// No description provided for @conversationDeleted.
  ///
  /// In en, this message translates to:
  /// **'Chat deleted'**
  String get conversationDeleted;

  /// No description provided for @conversationCleared.
  ///
  /// In en, this message translates to:
  /// **'Chat cleared'**
  String get conversationCleared;

  /// No description provided for @messageUpdated.
  ///
  /// In en, this message translates to:
  /// **'Message updated'**
  String get messageUpdated;

  /// No description provided for @promptLibrary.
  ///
  /// In en, this message translates to:
  /// **'Prompt library'**
  String get promptLibrary;

  /// No description provided for @promptLibraryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved prompts yet. Type a prompt in the composer and save it here.'**
  String get promptLibraryEmpty;

  /// No description provided for @promptSaveCurrent.
  ///
  /// In en, this message translates to:
  /// **'Save current text'**
  String get promptSaveCurrent;

  /// No description provided for @promptTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Prompt title'**
  String get promptTitleLabel;

  /// No description provided for @promptBodyLabel.
  ///
  /// In en, this message translates to:
  /// **'Prompt text'**
  String get promptBodyLabel;

  /// No description provided for @promptSaved.
  ///
  /// In en, this message translates to:
  /// **'Prompt saved'**
  String get promptSaved;

  /// No description provided for @promptDeleted.
  ///
  /// In en, this message translates to:
  /// **'Prompt deleted'**
  String get promptDeleted;

  /// No description provided for @promptUse.
  ///
  /// In en, this message translates to:
  /// **'Use prompt'**
  String get promptUse;

  /// No description provided for @promptEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit prompt'**
  String get promptEdit;

  /// No description provided for @promptDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete prompt'**
  String get promptDelete;

  /// No description provided for @promptNeedText.
  ///
  /// In en, this message translates to:
  /// **'Type something in the composer first.'**
  String get promptNeedText;

  /// No description provided for @copyCode.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get copyCode;

  /// No description provided for @usageContext.
  ///
  /// In en, this message translates to:
  /// **'Context'**
  String get usageContext;

  /// No description provided for @usageReply.
  ///
  /// In en, this message translates to:
  /// **'Reply'**
  String get usageReply;

  /// No description provided for @usageDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Token usage'**
  String get usageDetailsTitle;

  /// No description provided for @usageDetailsPrompt.
  ///
  /// In en, this message translates to:
  /// **'Prompt tokens'**
  String get usageDetailsPrompt;

  /// No description provided for @usageDetailsCompletion.
  ///
  /// In en, this message translates to:
  /// **'Reply tokens'**
  String get usageDetailsCompletion;

  /// No description provided for @usageDetailsBudget.
  ///
  /// In en, this message translates to:
  /// **'Context budget'**
  String get usageDetailsBudget;

  /// No description provided for @usageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The provider did not report usage.'**
  String get usageUnavailable;

  /// No description provided for @usageReported.
  ///
  /// In en, this message translates to:
  /// **'Reported by the provider for the last request.'**
  String get usageReported;

  /// No description provided for @searchInChat.
  ///
  /// In en, this message translates to:
  /// **'Search this chat'**
  String get searchInChat;

  /// No description provided for @searchInChatHint.
  ///
  /// In en, this message translates to:
  /// **'Search messages'**
  String get searchInChatHint;

  /// No description provided for @searchNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches in the loaded messages.'**
  String get searchNoMatches;

  /// No description provided for @searchMatches.
  ///
  /// In en, this message translates to:
  /// **'matches'**
  String get searchMatches;

  /// No description provided for @searchLoadedOnly.
  ///
  /// In en, this message translates to:
  /// **'Only the loaded part of the chat is searched.'**
  String get searchLoadedOnly;

  /// No description provided for @moreActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get moreActions;

  /// No description provided for @chatInstructions.
  ///
  /// In en, this message translates to:
  /// **'Chat instructions'**
  String get chatInstructions;

  /// No description provided for @chatInstructionsHint.
  ///
  /// In en, this message translates to:
  /// **'Tell the model how to answer in this chat…'**
  String get chatInstructionsHint;

  /// No description provided for @chatInstructionsHelp.
  ///
  /// In en, this message translates to:
  /// **'These apply only to this chat, after your global instructions.'**
  String get chatInstructionsHelp;

  /// No description provided for @chatInstructionsSaved.
  ///
  /// In en, this message translates to:
  /// **'Chat instructions saved'**
  String get chatInstructionsSaved;

  /// No description provided for @chatInstructionsCleared.
  ///
  /// In en, this message translates to:
  /// **'Chat instructions cleared'**
  String get chatInstructionsCleared;

  /// No description provided for @chatInstructionsClear.
  ///
  /// In en, this message translates to:
  /// **'Clear instructions'**
  String get chatInstructionsClear;

  /// No description provided for @webSearch.
  ///
  /// In en, this message translates to:
  /// **'Web search'**
  String get webSearch;

  /// No description provided for @webSearchNeedsKey.
  ///
  /// In en, this message translates to:
  /// **'Add an Exa API key in Settings to use web search.'**
  String get webSearchNeedsKey;

  /// No description provided for @webSearchSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Web search'**
  String get webSearchSettingsTitle;

  /// No description provided for @webSearchSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Answers can cite live web results. Create an Exa API key at exa.ai and paste it here.'**
  String get webSearchSettingsSubtitle;

  /// No description provided for @webSearchKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'Exa API key'**
  String get webSearchKeyLabel;

  /// No description provided for @webSearchKeyConfigured.
  ///
  /// In en, this message translates to:
  /// **'A search key is configured'**
  String get webSearchKeyConfigured;

  /// No description provided for @webSearchKeyMissing.
  ///
  /// In en, this message translates to:
  /// **'No search key configured'**
  String get webSearchKeyMissing;

  /// No description provided for @webSearchKeySaved.
  ///
  /// In en, this message translates to:
  /// **'Search key saved'**
  String get webSearchKeySaved;

  /// No description provided for @webSearchKeyRemoved.
  ///
  /// In en, this message translates to:
  /// **'Search key removed'**
  String get webSearchKeyRemoved;

  /// No description provided for @webSearchFailed.
  ///
  /// In en, this message translates to:
  /// **'Web search failed; your message was sent without results.'**
  String get webSearchFailed;

  /// No description provided for @webSearchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No search results; your message was sent without them.'**
  String get webSearchEmpty;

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
  /// **'Read the full policy at:'**
  String get privacyPolicyLocation;

  /// No description provided for @settingsKeyStorageFailed.
  ///
  /// In en, this message translates to:
  /// **'The key could not be stored securely on this device. It will be used only for this session.'**
  String get settingsKeyStorageFailed;

  /// No description provided for @settingsEncryptionMigrationFailed.
  ///
  /// In en, this message translates to:
  /// **'Some saved chats couldn\'t be encrypted. Retry to secure them.'**
  String get settingsEncryptionMigrationFailed;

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

  /// No description provided for @persistenceFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save your changes. Please try again.'**
  String get persistenceFailed;

  /// No description provided for @settingsSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get settingsSaved;

  /// No description provided for @settingsSavedForSession.
  ///
  /// In en, this message translates to:
  /// **'Saved for this session'**
  String get settingsSavedForSession;

  /// No description provided for @generatingInAnotherChat.
  ///
  /// In en, this message translates to:
  /// **'Finishing a reply in another chat…'**
  String get generatingInAnotherChat;

  /// No description provided for @reminderUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update the reminder. Please try again.'**
  String get reminderUpdateFailed;

  /// No description provided for @startupErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start the app'**
  String get startupErrorTitle;

  /// No description provided for @startupErrorBody.
  ///
  /// In en, this message translates to:
  /// **'Your saved data is safe on this device. Retry to continue.'**
  String get startupErrorBody;

  /// No description provided for @recoveryCodeTitle.
  ///
  /// In en, this message translates to:
  /// **'Save your recovery code'**
  String get recoveryCodeTitle;

  /// No description provided for @recoveryCodeBody.
  ///
  /// In en, this message translates to:
  /// **'This one-time code restores your encrypted chats if this device loses its key. Write it down and keep it somewhere safe. We won\'t show it again.'**
  String get recoveryCodeBody;

  /// No description provided for @recoveryCodeCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get recoveryCodeCopy;

  /// No description provided for @recoveryCodeCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get recoveryCodeCopied;

  /// No description provided for @recoveryCodeSaved.
  ///
  /// In en, this message translates to:
  /// **'I saved it'**
  String get recoveryCodeSaved;

  /// No description provided for @recoveryCodeSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip for now'**
  String get recoveryCodeSkip;

  /// No description provided for @recoveryCodeSkipWarning.
  ///
  /// In en, this message translates to:
  /// **'Without a recovery code, losing this device\'s key means your saved chats can\'t be restored.'**
  String get recoveryCodeSkipWarning;

  /// No description provided for @recoveryCodeUse.
  ///
  /// In en, this message translates to:
  /// **'Use recovery code'**
  String get recoveryCodeUse;

  /// No description provided for @recoveryCodeEnterTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter recovery code'**
  String get recoveryCodeEnterTitle;

  /// No description provided for @recoveryCodeInvalid.
  ///
  /// In en, this message translates to:
  /// **'That code doesn\'t match. Check it and try again.'**
  String get recoveryCodeInvalid;

  /// No description provided for @settingsRecovery.
  ///
  /// In en, this message translates to:
  /// **'Chat recovery'**
  String get settingsRecovery;

  /// No description provided for @settingsRecoverySetUp.
  ///
  /// In en, this message translates to:
  /// **'Set up recovery code'**
  String get settingsRecoverySetUp;

  /// No description provided for @settingsRecoveryConfigured.
  ///
  /// In en, this message translates to:
  /// **'Recovery code is configured'**
  String get settingsRecoveryConfigured;

  /// No description provided for @settingsRecoveryRegenerate.
  ///
  /// In en, this message translates to:
  /// **'Replace recovery code'**
  String get settingsRecoveryRegenerate;

  /// No description provided for @webSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Encrypt your chats'**
  String get webSetupTitle;

  /// No description provided for @webSetupBody.
  ///
  /// In en, this message translates to:
  /// **'Choose a passphrase to encrypt chats saved in this browser. The passphrase is never stored and the key stays in memory only for this visit.'**
  String get webSetupBody;

  /// No description provided for @webPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Passphrase'**
  String get webPassphrase;

  /// No description provided for @webPassphraseConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm passphrase'**
  String get webPassphraseConfirm;

  /// No description provided for @webPassphraseTooShort.
  ///
  /// In en, this message translates to:
  /// **'Use at least 8 characters.'**
  String get webPassphraseTooShort;

  /// No description provided for @webPassphraseMismatch.
  ///
  /// In en, this message translates to:
  /// **'The passphrases don\'t match.'**
  String get webPassphraseMismatch;

  /// No description provided for @webSetupAction.
  ///
  /// In en, this message translates to:
  /// **'Encrypt and continue'**
  String get webSetupAction;

  /// No description provided for @webUnlockTitle.
  ///
  /// In en, this message translates to:
  /// **'Unlock your chats'**
  String get webUnlockTitle;

  /// No description provided for @webUnlockBody.
  ///
  /// In en, this message translates to:
  /// **'Enter your passphrase to decrypt the chats saved in this browser.'**
  String get webUnlockBody;

  /// No description provided for @webUnlockAction.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get webUnlockAction;

  /// No description provided for @webWrongPassphrase.
  ///
  /// In en, this message translates to:
  /// **'That passphrase didn\'t work. Try again.'**
  String get webWrongPassphrase;

  /// No description provided for @webSessionOnly.
  ///
  /// In en, this message translates to:
  /// **'Continue without saving'**
  String get webSessionOnly;

  /// No description provided for @webSessionOnlyWarning.
  ///
  /// In en, this message translates to:
  /// **'Conversations from this session won\'t be saved. Existing encrypted chats stay untouched and will need the passphrase or recovery code next time. Other app settings may still be stored.'**
  String get webSessionOnlyWarning;

  /// No description provided for @webRecoveredSetPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Recovery code accepted. Set a new passphrase.'**
  String get webRecoveredSetPassphrase;

  /// No description provided for @webResetHistory.
  ///
  /// In en, this message translates to:
  /// **'Reset encrypted history'**
  String get webResetHistory;

  /// No description provided for @webEncryptionConflict.
  ///
  /// In en, this message translates to:
  /// **'This browser already has encrypted chats. Unlock with the recovery code or reset them.'**
  String get webEncryptionConflict;

  /// No description provided for @advancedSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Advanced settings'**
  String get advancedSettingsTitle;

  /// No description provided for @advancedSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Context, generation, network and input limits'**
  String get advancedSettingsSubtitle;

  /// No description provided for @advancedContextSection.
  ///
  /// In en, this message translates to:
  /// **'Context'**
  String get advancedContextSection;

  /// No description provided for @advancedContextPolicy.
  ///
  /// In en, this message translates to:
  /// **'Context policy'**
  String get advancedContextPolicy;

  /// No description provided for @advancedContextPolicyHelp.
  ///
  /// In en, this message translates to:
  /// **'Auto keeps what fits the budget. Full sends the whole thread. Custom uses the budget below.'**
  String get advancedContextPolicyHelp;

  /// No description provided for @advancedContextPolicyAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get advancedContextPolicyAuto;

  /// No description provided for @advancedContextPolicyFull.
  ///
  /// In en, this message translates to:
  /// **'Full'**
  String get advancedContextPolicyFull;

  /// No description provided for @advancedContextPolicyCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get advancedContextPolicyCustom;

  /// No description provided for @advancedContextBudget.
  ///
  /// In en, this message translates to:
  /// **'Context budget (tokens)'**
  String get advancedContextBudget;

  /// No description provided for @advancedGenerationSection.
  ///
  /// In en, this message translates to:
  /// **'Generation'**
  String get advancedGenerationSection;

  /// No description provided for @advancedMaxTokens.
  ///
  /// In en, this message translates to:
  /// **'Maximum output tokens'**
  String get advancedMaxTokens;

  /// No description provided for @advancedTemperature.
  ///
  /// In en, this message translates to:
  /// **'Temperature'**
  String get advancedTemperature;

  /// No description provided for @advancedTemperatureHelp.
  ///
  /// In en, this message translates to:
  /// **'0–2. Leave empty for the provider default.'**
  String get advancedTemperatureHelp;

  /// No description provided for @advancedTopP.
  ///
  /// In en, this message translates to:
  /// **'Top P'**
  String get advancedTopP;

  /// No description provided for @advancedTopPHelp.
  ///
  /// In en, this message translates to:
  /// **'0–1. Leave empty for the provider default.'**
  String get advancedTopPHelp;

  /// No description provided for @advancedSeed.
  ///
  /// In en, this message translates to:
  /// **'Seed'**
  String get advancedSeed;

  /// No description provided for @advancedSeedHelp.
  ///
  /// In en, this message translates to:
  /// **'Leave empty for a random seed.'**
  String get advancedSeedHelp;

  /// No description provided for @advancedStop.
  ///
  /// In en, this message translates to:
  /// **'Stop sequences'**
  String get advancedStop;

  /// No description provided for @advancedStopHelp.
  ///
  /// In en, this message translates to:
  /// **'One per line, up to 4.'**
  String get advancedStopHelp;

  /// No description provided for @advancedTooManyStop.
  ///
  /// In en, this message translates to:
  /// **'Use at most 4 stop sequences.'**
  String get advancedTooManyStop;

  /// No description provided for @advancedNetworkSection.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get advancedNetworkSection;

  /// No description provided for @advancedTimeout.
  ///
  /// In en, this message translates to:
  /// **'Request timeout (seconds)'**
  String get advancedTimeout;

  /// No description provided for @advancedTimeoutHelp.
  ///
  /// In en, this message translates to:
  /// **'0 disables the timeout. Otherwise 30–1800.'**
  String get advancedTimeoutHelp;

  /// No description provided for @advancedRetries.
  ///
  /// In en, this message translates to:
  /// **'Retry attempts'**
  String get advancedRetries;

  /// No description provided for @advancedRetriesHelp.
  ///
  /// In en, this message translates to:
  /// **'0–5 automatic retries after a failed request.'**
  String get advancedRetriesHelp;

  /// No description provided for @advancedInputSection.
  ///
  /// In en, this message translates to:
  /// **'Input'**
  String get advancedInputSection;

  /// No description provided for @advancedMaxInput.
  ///
  /// In en, this message translates to:
  /// **'Maximum message characters'**
  String get advancedMaxInput;

  /// No description provided for @advancedSystemPromptMax.
  ///
  /// In en, this message translates to:
  /// **'Maximum system prompt characters'**
  String get advancedSystemPromptMax;

  /// No description provided for @advancedDisplaySection.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get advancedDisplaySection;

  /// No description provided for @advancedShowTrimNotice.
  ///
  /// In en, this message translates to:
  /// **'Show a notice when older context is trimmed'**
  String get advancedShowTrimNotice;

  /// No description provided for @advancedSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get advancedSave;

  /// No description provided for @advancedSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get advancedSaving;

  /// No description provided for @advancedSaved.
  ///
  /// In en, this message translates to:
  /// **'Advanced settings saved.'**
  String get advancedSaved;

  /// No description provided for @advancedSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the advanced settings.'**
  String get advancedSaveFailed;

  /// No description provided for @advancedReset.
  ///
  /// In en, this message translates to:
  /// **'Reset to defaults'**
  String get advancedReset;

  /// No description provided for @advancedResetDone.
  ///
  /// In en, this message translates to:
  /// **'Advanced settings reset to defaults.'**
  String get advancedResetDone;

  /// No description provided for @advancedInvalidNumber.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid number.'**
  String get advancedInvalidNumber;

  /// No description provided for @advancedOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'Enter a value between {min} and {max}.'**
  String advancedOutOfRange(String min, String max);

  /// No description provided for @advancedLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the advanced settings.'**
  String get advancedLoadFailed;

  /// No description provided for @advancedAttachmentsSection.
  ///
  /// In en, this message translates to:
  /// **'Attachments'**
  String get advancedAttachmentsSection;

  /// No description provided for @advancedAttachmentsPerMessage.
  ///
  /// In en, this message translates to:
  /// **'Attachments per message'**
  String get advancedAttachmentsPerMessage;

  /// No description provided for @advancedMaxAttachmentMb.
  ///
  /// In en, this message translates to:
  /// **'Maximum size per attachment (MB)'**
  String get advancedMaxAttachmentMb;

  /// No description provided for @advancedTotalAttachmentMb.
  ///
  /// In en, this message translates to:
  /// **'Maximum total per message (MB)'**
  String get advancedTotalAttachmentMb;

  /// No description provided for @advancedTextFileMb.
  ///
  /// In en, this message translates to:
  /// **'Maximum text file size (MB)'**
  String get advancedTextFileMb;

  /// No description provided for @advancedPdfOcrPages.
  ///
  /// In en, this message translates to:
  /// **'PDF pages rendered when text is missing'**
  String get advancedPdfOcrPages;

  /// No description provided for @advancedImageMaxDimension.
  ///
  /// In en, this message translates to:
  /// **'Maximum image dimension (px)'**
  String get advancedImageMaxDimension;

  /// No description provided for @advancedTranscriptionModel.
  ///
  /// In en, this message translates to:
  /// **'Transcription model'**
  String get advancedTranscriptionModel;

  /// No description provided for @advancedTranscriptionLanguage.
  ///
  /// In en, this message translates to:
  /// **'Transcription language code'**
  String get advancedTranscriptionLanguage;

  /// No description provided for @advancedVideoFrames.
  ///
  /// In en, this message translates to:
  /// **'Video frames per attachment'**
  String get advancedVideoFrames;

  /// No description provided for @attachFile.
  ///
  /// In en, this message translates to:
  /// **'Attach file'**
  String get attachFile;

  /// No description provided for @attachPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get attachPhoto;

  /// No description provided for @attachFromFiles.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get attachFromFiles;

  /// No description provided for @attachmentsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Attachments are not available on this platform.'**
  String get attachmentsUnavailable;

  /// No description provided for @attachmentNormalizing.
  ///
  /// In en, this message translates to:
  /// **'Preparing…'**
  String get attachmentNormalizing;

  /// No description provided for @attachmentReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get attachmentReady;

  /// No description provided for @attachmentDescribed.
  ///
  /// In en, this message translates to:
  /// **'Described for this model'**
  String get attachmentDescribed;

  /// No description provided for @attachmentFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not prepare this file.'**
  String get attachmentFailed;

  /// No description provided for @attachmentUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This file type is not supported.'**
  String get attachmentUnsupported;

  /// No description provided for @attachmentTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The file is larger than the configured limit.'**
  String get attachmentTooLarge;

  /// No description provided for @attachmentTooMany.
  ///
  /// In en, this message translates to:
  /// **'Too many attachments for one message.'**
  String get attachmentTooMany;

  /// No description provided for @attachmentTotalTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The attachments exceed the per-message total limit.'**
  String get attachmentTotalTooLarge;

  /// No description provided for @attachmentEmptyPdf.
  ///
  /// In en, this message translates to:
  /// **'The PDF has no text layer.'**
  String get attachmentEmptyPdf;

  /// No description provided for @attachmentProvenanceVision.
  ///
  /// In en, this message translates to:
  /// **'Described'**
  String get attachmentProvenanceVision;

  /// No description provided for @attachmentProvenanceOcr.
  ///
  /// In en, this message translates to:
  /// **'OCR'**
  String get attachmentProvenanceOcr;

  /// No description provided for @attachmentProvenanceTranscript.
  ///
  /// In en, this message translates to:
  /// **'Transcript'**
  String get attachmentProvenanceTranscript;

  /// No description provided for @attachmentProvenanceFrames.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get attachmentProvenanceFrames;

  /// No description provided for @attachmentRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove attachment'**
  String get attachmentRemove;

  /// No description provided for @voiceStart.
  ///
  /// In en, this message translates to:
  /// **'Voice input'**
  String get voiceStart;

  /// No description provided for @voiceStop.
  ///
  /// In en, this message translates to:
  /// **'Stop dictation'**
  String get voiceStop;

  /// No description provided for @voiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Voice input is not available on this platform.'**
  String get voiceUnavailable;

  /// No description provided for @voicePermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Microphone or speech recognition permission was denied.'**
  String get voicePermissionDenied;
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
