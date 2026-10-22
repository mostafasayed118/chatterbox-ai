/// Fallback copy for failures the chat layer produces itself.
///
/// The chat layer has no `BuildContext`, so it cannot call
/// `AppLocalizations`. It tags each failure with a `ChatErrorCode` and the UI
/// renders the localized string; the text here is the non-UI fallback (logs,
/// tests, any future surface without a locale).
///
/// All user-facing copy lives in `lib/l10n/app_*.arb` — do not add strings
/// here.
class AppStrings {
  static const String reasoningBudgetExhausted =
      'The model spent its whole token budget on reasoning and returned no '
      'answer. Try again, or pick a different model.';

  static const String unknownError =
      'Something went wrong while talking to the model. Please try again.';
}
