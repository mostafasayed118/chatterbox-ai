class AppStrings {
  //! onboarding screen
  static const String onboardingTitle = "Your AI Assistant";
  static const String onboardingSubTitle =
      "Using this app, you can ask your questions and receive answers using an artificial intelligence assistant.";

  //! Home screen
  static const String homeScreenTitle = "ChatterBox AI";
  static const String online = "Online";
  static const String offline = "Offline";
  static const String searchHint = "Write your message here";
  static const String chatEmptyTitle = "Start a conversation";
  static const String chatEmptySubtitle =
      "Ask anything. Your messages are sent to the AI provider you configured.";
  static const String chatEmptyPrompt = "Explain quantum computing simply";
  static const String chatEmptyPromptTwo = "Write a haiku about autumn";
  static const String chatEmptyPromptThree = "Draft a polite follow-up email";

  //! Chat bubble semantics
  static const String youSaid = "You said";
  static const String aiSaid = "AI said";
  static const String errorLabel = "Error";
  static const String thinking = "Thinking";
  static const String sendMessage = "Send message";
  static const String clearConversation = "Clear conversation";
  static const String toggleDarkMode = "Toggle dark mode";
  static const String messageInput = "Message input";

  //! Errors
  static const String searchError = "Please write your message";
  static const String unknownError =
      "Something went wrong while talking to the model. Please try again.";
  static const String reasoningBudgetExhausted =
      "The model spent its whole token budget on reasoning and returned no "
      "answer. Try again, or pick a different model.";
  static const String retry = "Retry";
  static const String apiKeyMissingTitle = "No API key configured";
  static const String apiKeyMissingBody =
      "Add your River AI key in Settings to start chatting.";

  //! Model picker
  static const String selectModel = "Select model";
  static const String modelLoading = "Loading models...";
  static const String modelUnavailable = "Models unavailable";
  static const String openSettings = "Open Settings";

  //! Settings screen
  static const String settingsTitle = "Settings";
  static const String settingsApiKey = "River AI API key";
  static const String settingsApiKeyHint =
      "Stored on this device only. Never commit it to the repository.";
  static const String settingsApiKeyConfigured = "A key is configured";
  static const String settingsApiKeyMissing = "No key configured";
  static const String settingsSave = "Save";
  static const String settingsClearKey = "Remove key";
  static const String settingsBaseUrl = "Backend base URL";
  static const String settingsBaseUrlHint =
      "Point this at your own backend proxy for production builds.";
  static const String settingsModel = "Model";
  static const String settingsTheme = "Theme";
  static const String settingsThemeLight = "Light";
  static const String settingsThemeDark = "Dark";
  static const String settingsClearChat = "Clear conversation";
  static const String settingsSecurityNote =
      "A key stored on a device can be extracted from the app: it is kept in "
      "plaintext in local preferences. For a store release, point the base URL "
      "at a backend proxy that holds the key server-side.";

  //! Common
  static const String continueButton = "Continue";
  static const String cancel = "Cancel";
  static const String done = "Done";

  //! Conversations
  static const String conversationsTitle = "Chats";
  static const String newChat = "New chat";
  static const String noConversations = "No conversations yet";
  static const String deleteConversation = "Delete chat";
  static const String deleteConversationConfirm =
      "Delete this chat? This cannot be undone.";
  static const String conversationUntitled = "New chat";

  //! app name
  static const String appName = "ChatterBox AI";
}
