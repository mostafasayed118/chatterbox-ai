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
  String get onboardingKeyTitle => 'Add your River AI key';

  @override
  String get onboardingKeyAction => 'Save key and continue';

  @override
  String get onboardingLater => 'Later';

  @override
  String get onboardingKeyRequired => 'Enter your API key, or choose Later.';

  @override
  String get onboardingKeyInvalid => 'The API key should start with rv_.';

  @override
  String get continueButton => 'Continue';

  @override
  String get cancel => 'Cancel';

  @override
  String get done => 'Done';

  @override
  String get homeTitle => 'ChatterBox AI';

  @override
  String get online => 'Ready';

  @override
  String get offline => 'Unavailable';

  @override
  String get messageHint => 'Message';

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
  String get copyFailed => 'Couldn\'t copy to the clipboard.';

  @override
  String get sendMessage => 'Send message';

  @override
  String get clearConversation => 'Clear conversation';

  @override
  String get messageInput => 'Message input';

  @override
  String get emptyTitle => 'Start a conversation';

  @override
  String get emptySubtitle =>
      'Ask anything. Your messages are sent to the AI provider you configured.';

  @override
  String get emptyPromptOne => 'Explain quantum computing';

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
  String get errorOutOfCredits =>
      'The River AI account has no remaining credit. Top it up and try again.';

  @override
  String get errorTimeout => 'The model took too long to answer. Try again.';

  @override
  String get errorContextLength =>
      'The conversation is too long for this model. Start a new chat or raise the context budget in Advanced settings.';

  @override
  String get errorContentFilter =>
      'The model stopped because of a safety filter. The partial answer is kept.';

  @override
  String get retry => 'Retry';

  @override
  String get regenerate => 'Regenerate';

  @override
  String get editMessage => 'Edit message';

  @override
  String get stopGenerating => 'Stop generating';

  @override
  String get answerTruncated => 'The answer was cut off at the token limit.';

  @override
  String get imageNotShown => 'Image not shown';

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
  String get settingsBaseUrlInvalid =>
      'Enter a valid HTTPS URL with a host and no username, query or fragment.';

  @override
  String get baseUrlErrorInsecure => 'The base URL must use HTTPS.';

  @override
  String get baseUrlErrorUserInfo =>
      'Remove the username/password from the URL.';

  @override
  String get baseUrlErrorMissingHost => 'Enter a host name.';

  @override
  String get baseUrlErrorFragment => 'Remove the query/fragment from the URL.';

  @override
  String get settingsBaseUrlHostChangedTitle => 'Change AI provider?';

  @override
  String settingsBaseUrlHostChangedBody(String host) {
    return 'The API key will be sent to $host. Only continue if you trust this provider.';
  }

  @override
  String get settingsBaseUrlHostChangedConfirm => 'Use this provider';

  @override
  String get settingsEnvKeyInUse => 'A build-time key is in use.';

  @override
  String get settingsSystemPrompt => 'Custom instructions';

  @override
  String get settingsSystemPromptLabel => 'System prompt';

  @override
  String settingsSystemPromptHelp(int max) {
    return 'Sent at the start of every request, before your messages. Maximum $max characters.';
  }

  @override
  String get settingsSystemPromptSave => 'Save prompt';

  @override
  String get settingsSystemPromptClear => 'Clear prompt';

  @override
  String get settingsSystemPromptSaved => 'Custom instructions saved';

  @override
  String get settingsSystemPromptCleared => 'Custom instructions cleared';

  @override
  String get settingsModel => 'Model';

  @override
  String get modelCapabilityVision => 'Vision';

  @override
  String get modelCapabilityReasoning => 'Reasoning';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageArabic => 'Arabic';

  @override
  String get settingsClearAllChats => 'Clear all chats';

  @override
  String get deleteAllChatsConfirmTitle => 'Delete all chats?';

  @override
  String get deleteAllChatsConfirmBody =>
      'This deletes every saved conversation. This cannot be undone.';

  @override
  String get deleteAllChatsConfirm => 'Delete all';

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
  String get chatLimitReached =>
      'You have reached the 100-chat limit. Delete a chat to start a new one.';

  @override
  String chatContextTrimmed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Older context was trimmed to fit the model ($count messages dropped).',
      one: 'Older context was trimmed to fit the model.',
    );
    return '$_temp0';
  }

  @override
  String get chatContentFiltered =>
      'The model stopped at a safety filter. The partial answer is kept.';

  @override
  String get chatRetrying => 'The request failed. Retrying automatically…';

  @override
  String get deleteConversation => 'Delete chat';

  @override
  String get renameConversation => 'Rename chat';

  @override
  String get conversationTitleLabel => 'Chat title';

  @override
  String get exportConversation => 'Export chat';

  @override
  String get deleteConversationConfirm =>
      'Delete this chat? This cannot be undone.';

  @override
  String get conversationUntitled => 'New chat';

  @override
  String get conversationRenamed => 'Chat renamed';

  @override
  String get conversationDeleted => 'Chat deleted';

  @override
  String get conversationCleared => 'Chat cleared';

  @override
  String get messageUpdated => 'Message updated';

  @override
  String get promptLibrary => 'Prompt library';

  @override
  String get promptLibraryEmpty =>
      'No saved prompts yet. Type a prompt in the composer and save it here.';

  @override
  String get promptSaveCurrent => 'Save current text';

  @override
  String get promptTitleLabel => 'Prompt title';

  @override
  String get promptBodyLabel => 'Prompt text';

  @override
  String get promptSaved => 'Prompt saved';

  @override
  String get promptDeleted => 'Prompt deleted';

  @override
  String get promptUse => 'Use prompt';

  @override
  String get promptEdit => 'Edit prompt';

  @override
  String get promptDelete => 'Delete prompt';

  @override
  String get promptNeedText => 'Type something in the composer first.';

  @override
  String get copyCode => 'Copy code';

  @override
  String get usageContext => 'Context';

  @override
  String get usageReply => 'Reply';

  @override
  String get usageDetailsTitle => 'Token usage';

  @override
  String get usageDetailsPrompt => 'Prompt tokens';

  @override
  String get usageDetailsCompletion => 'Reply tokens';

  @override
  String get usageDetailsBudget => 'Context budget';

  @override
  String get usageUnavailable => 'The provider did not report usage.';

  @override
  String get usageReported => 'Reported by the provider for the last request.';

  @override
  String get searchInChat => 'Search this chat';

  @override
  String get searchInChatHint => 'Search messages';

  @override
  String get searchNoMatches => 'No matches in the loaded messages.';

  @override
  String get searchMatches => 'matches';

  @override
  String get searchLoadedOnly =>
      'Only the loaded part of the chat is searched.';

  @override
  String get moreActions => 'More actions';

  @override
  String get chatInstructions => 'Chat instructions';

  @override
  String get chatInstructionsHint =>
      'Tell the model how to answer in this chat…';

  @override
  String get chatInstructionsHelp =>
      'These apply only to this chat, after your global instructions.';

  @override
  String get chatInstructionsSaved => 'Chat instructions saved';

  @override
  String get chatInstructionsCleared => 'Chat instructions cleared';

  @override
  String get chatInstructionsClear => 'Clear instructions';

  @override
  String get webSearch => 'Web search';

  @override
  String get webSearchNeedsKey =>
      'Add an Exa API key in Settings to use web search.';

  @override
  String get webSearchSettingsTitle => 'Web search';

  @override
  String get webSearchSettingsSubtitle =>
      'Answers can cite live web results. Create an Exa API key at exa.ai and paste it here.';

  @override
  String get webSearchKeyLabel => 'Exa API key';

  @override
  String get webSearchKeyConfigured => 'A search key is configured';

  @override
  String get webSearchKeyMissing => 'No search key configured';

  @override
  String get webSearchKeySaved => 'Search key saved';

  @override
  String get webSearchKeyRemoved => 'Search key removed';

  @override
  String get webSearchFailed =>
      'Web search failed; your message was sent without results.';

  @override
  String get webSearchEmpty =>
      'No search results; your message was sent without them.';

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

  @override
  String get privacyPolicyLocation => 'Read the full policy at:';

  @override
  String get settingsKeyStorageFailed =>
      'The key could not be stored securely on this device. It will be used only for this session.';

  @override
  String get settingsEncryptionMigrationFailed =>
      'Some saved chats couldn\'t be encrypted. Retry to secure them.';

  @override
  String get notificationsUnsupported =>
      'Reminders are not available on this platform.';

  @override
  String get clearConversationConfirmTitle => 'Clear this conversation?';

  @override
  String get clearConversationConfirmBody =>
      'This deletes the messages in this chat. This cannot be undone.';

  @override
  String get persistenceFailed =>
      'Couldn\'t save your changes. Please try again.';

  @override
  String get settingsSaved => 'Saved';

  @override
  String get settingsSavedForSession => 'Saved for this session';

  @override
  String get generatingInAnotherChat => 'Finishing a reply in another chat…';

  @override
  String get reminderUpdateFailed =>
      'Couldn\'t update the reminder. Please try again.';

  @override
  String get startupErrorTitle => 'Couldn\'t start the app';

  @override
  String get startupErrorBody =>
      'Your saved data is safe on this device. Retry to continue.';

  @override
  String get recoveryCodeTitle => 'Save your recovery code';

  @override
  String get recoveryCodeBody =>
      'This one-time code restores your encrypted chats if this device loses its key. Write it down and keep it somewhere safe. We won\'t show it again.';

  @override
  String get recoveryCodeCopy => 'Copy code';

  @override
  String get recoveryCodeCopied => 'Copied';

  @override
  String get recoveryCodeSaved => 'I saved it';

  @override
  String get recoveryCodeSkip => 'Skip for now';

  @override
  String get recoveryCodeSkipWarning =>
      'Without a recovery code, losing this device\'s key means your saved chats can\'t be restored.';

  @override
  String get recoveryCodeUse => 'Use recovery code';

  @override
  String get recoveryCodeEnterTitle => 'Enter recovery code';

  @override
  String get recoveryCodeInvalid =>
      'That code doesn\'t match. Check it and try again.';

  @override
  String get settingsRecovery => 'Chat recovery';

  @override
  String get settingsRecoverySetUp => 'Set up recovery code';

  @override
  String get settingsRecoveryConfigured => 'Recovery code is configured';

  @override
  String get settingsRecoveryRegenerate => 'Replace recovery code';

  @override
  String get webSetupTitle => 'Encrypt your chats';

  @override
  String get webSetupBody =>
      'Choose a passphrase to encrypt chats saved in this browser. The passphrase is never stored and the key stays in memory only for this visit.';

  @override
  String get webPassphrase => 'Passphrase';

  @override
  String get webPassphraseConfirm => 'Confirm passphrase';

  @override
  String get webPassphraseTooShort => 'Use at least 8 characters.';

  @override
  String get webPassphraseMismatch => 'The passphrases don\'t match.';

  @override
  String get webSetupAction => 'Encrypt and continue';

  @override
  String get webUnlockTitle => 'Unlock your chats';

  @override
  String get webUnlockBody =>
      'Enter your passphrase to decrypt the chats saved in this browser.';

  @override
  String get webUnlockAction => 'Unlock';

  @override
  String get webWrongPassphrase => 'That passphrase didn\'t work. Try again.';

  @override
  String get webSessionOnly => 'Continue without saving';

  @override
  String get webSessionOnlyWarning =>
      'Conversations from this session won\'t be saved. Existing encrypted chats stay untouched and will need the passphrase or recovery code next time. Other app settings may still be stored.';

  @override
  String get webRecoveredSetPassphrase =>
      'Recovery code accepted. Set a new passphrase.';

  @override
  String get webResetHistory => 'Reset encrypted history';

  @override
  String get webEncryptionConflict =>
      'This browser already has encrypted chats. Unlock with the recovery code or reset them.';

  @override
  String get advancedSettingsTitle => 'Advanced settings';

  @override
  String get advancedSettingsSubtitle =>
      'Context, generation, network and input limits';

  @override
  String get advancedContextSection => 'Context';

  @override
  String get advancedContextPolicy => 'Context policy';

  @override
  String get advancedContextPolicyHelp =>
      'Auto keeps what fits the budget. Full sends the whole thread. Custom uses the budget below.';

  @override
  String get advancedContextPolicyAuto => 'Auto';

  @override
  String get advancedContextPolicyFull => 'Full';

  @override
  String get advancedContextPolicyCustom => 'Custom';

  @override
  String get advancedContextBudget => 'Context budget (tokens)';

  @override
  String get advancedGenerationSection => 'Generation';

  @override
  String get advancedMaxTokens => 'Maximum output tokens';

  @override
  String get advancedTemperature => 'Temperature';

  @override
  String get advancedTemperatureHelp =>
      '0–2. Leave empty for the provider default.';

  @override
  String get advancedTopP => 'Top P';

  @override
  String get advancedTopPHelp => '0–1. Leave empty for the provider default.';

  @override
  String get advancedSeed => 'Seed';

  @override
  String get advancedSeedHelp => 'Leave empty for a random seed.';

  @override
  String get advancedStop => 'Stop sequences';

  @override
  String get advancedStopHelp => 'One per line, up to 4.';

  @override
  String get advancedTooManyStop => 'Use at most 4 stop sequences.';

  @override
  String get advancedNetworkSection => 'Network';

  @override
  String get advancedTimeout => 'Request timeout (seconds)';

  @override
  String get advancedTimeoutHelp =>
      '0 disables the timeout. Otherwise 30–1800.';

  @override
  String get advancedRetries => 'Retry attempts';

  @override
  String get advancedRetriesHelp =>
      '0–5 automatic retries after a failed request.';

  @override
  String get advancedInputSection => 'Input';

  @override
  String get advancedMaxInput => 'Maximum message characters';

  @override
  String get advancedSystemPromptMax => 'Maximum system prompt characters';

  @override
  String get advancedDisplaySection => 'Display';

  @override
  String get advancedShowTrimNotice =>
      'Show a notice when older context is trimmed';

  @override
  String get advancedSave => 'Save';

  @override
  String get advancedSaving => 'Saving…';

  @override
  String get advancedSaved => 'Advanced settings saved.';

  @override
  String get advancedSaveFailed => 'Could not save the advanced settings.';

  @override
  String get advancedReset => 'Reset to defaults';

  @override
  String get advancedResetDone => 'Advanced settings reset to defaults.';

  @override
  String get advancedInvalidNumber => 'Enter a valid number.';

  @override
  String advancedOutOfRange(String min, String max) {
    return 'Enter a value between $min and $max.';
  }

  @override
  String get advancedLoadFailed => 'Could not load the advanced settings.';

  @override
  String get advancedAttachmentsSection => 'Attachments';

  @override
  String get advancedAttachmentsPerMessage => 'Attachments per message';

  @override
  String get advancedMaxAttachmentMb => 'Maximum size per attachment (MB)';

  @override
  String get advancedTotalAttachmentMb => 'Maximum total per message (MB)';

  @override
  String get advancedTextFileMb => 'Maximum text file size (MB)';

  @override
  String get advancedPdfOcrPages => 'PDF pages rendered when text is missing';

  @override
  String get advancedImageMaxDimension => 'Maximum image dimension (px)';

  @override
  String get advancedTranscriptionModel => 'Transcription model';

  @override
  String get advancedTranscriptionLanguage => 'Transcription language code';

  @override
  String get advancedVideoFrames => 'Video frames per attachment';

  @override
  String get attachFile => 'Attach file';

  @override
  String get attachPhoto => 'Photo';

  @override
  String get attachFromFiles => 'File';

  @override
  String get attachmentsUnavailable =>
      'Attachments are not available on this platform.';

  @override
  String get attachmentNormalizing => 'Preparing…';

  @override
  String get attachmentReady => 'Ready';

  @override
  String get attachmentDescribed => 'Described for this model';

  @override
  String get attachmentFailed => 'Could not prepare this file.';

  @override
  String get attachmentUnsupported => 'This file type is not supported.';

  @override
  String get attachmentTooLarge =>
      'The file is larger than the configured limit.';

  @override
  String get attachmentTooMany => 'Too many attachments for one message.';

  @override
  String get attachmentTotalTooLarge =>
      'The attachments exceed the per-message total limit.';

  @override
  String get attachmentEmptyPdf => 'The PDF has no text layer.';

  @override
  String get attachmentProvenanceVision => 'Described';

  @override
  String get attachmentProvenanceOcr => 'OCR';

  @override
  String get attachmentProvenanceTranscript => 'Transcript';

  @override
  String get attachmentProvenanceFrames => 'Pages';

  @override
  String get attachmentRemove => 'Remove attachment';

  @override
  String get voiceStart => 'Voice input';

  @override
  String get voiceStop => 'Stop dictation';

  @override
  String get voiceUnavailable =>
      'Voice input is not available on this platform.';

  @override
  String get voicePermissionDenied =>
      'Microphone or speech recognition permission was denied.';
}
