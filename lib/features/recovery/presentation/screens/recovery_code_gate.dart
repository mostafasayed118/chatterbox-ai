import 'package:chat_ai_app/core/presentation/clipboard/clipboard_service.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/recovery/domain/ports/recovery_service.dart';
import 'package:chat_ai_app/features/recovery/presentation/providers/recovery_providers.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Four 4-character groups per line.
///
/// A group must never break across lines: the code is transcribed by hand, so
/// the display only wraps after a hyphen. Four groups (19 characters) is the
/// widest line that still fits a 360dp screen at the code's 16px monospace.
const int _groupsPerLine = 4;

/// Lays [code] out as [_groupsPerLine] groups per line.
///
/// The service groups the canonical code into 4-character blocks, so splitting
/// on the hyphen keeps every block whole.
String _displayCode(String code) {
  final List<String> groups = code.split('-');
  final List<String> lines = <String>[
    for (var i = 0; i < groups.length; i += _groupsPerLine)
      groups.skip(i).take(_groupsPerLine).join('-'),
  ];
  return lines.join('\n');
}

/// Blocks the app until the user saves or explicitly skips a recovery code.
///
/// The gate replaces the app in place (no route is pushed), so dismissing it
/// is never possible with the back button. It stays out of the way when
/// conversations are plaintext or when a decision already exists.
class RecoveryCodeGate extends ConsumerStatefulWidget {
  const RecoveryCodeGate({super.key, required this.child});

  /// The app content revealed once a decision has been stored.
  final Widget child;

  @override
  ConsumerState<RecoveryCodeGate> createState() => _RecoveryCodeGateState();
}

class _RecoveryCodeGateState extends ConsumerState<RecoveryCodeGate> {
  late final String _code;

  /// True while the key wrap is in flight. The button is disabled and a second
  /// call is refused: two concurrent wraps race their read-back verification,
  /// and the loser reports "persistence failed" over an app that did save.
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // Generated exactly once: a rebuild must never swap the code the user is
    // writing down while the "I saved it" action still wraps this one.
    // Plaintext launches have no cipher and never build the setup screen, so
    // the service (which boot alone can construct) is not read for them.
    _code =
        ref.read(conversationsEncryptedProvider)
            ? ref.read(recoveryCodeServiceProvider).generateCode()
            : '';
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copy() async {
    final bool copied = await ref.read(clipboardServiceProvider).setText(_code);
    if (!mounted || !copied) return;
    _showMessage(AppLocalizations.of(context).recoveryCodeCopied);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    bool saved = false;
    try {
      saved = await ref.read(recoveryCodeServiceProvider).configure(_code);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted || saved) return;
    _showMessage(AppLocalizations.of(context).persistenceFailed);
  }

  Future<void> _skip() async {
    bool skipped;
    try {
      skipped = await ref.read(recoveryCodeServiceProvider).skip();
    } on Object {
      skipped = false;
    }
    if (!mounted) return;
    if (skipped) {
      setState(() {});
    } else {
      _showMessage(AppLocalizations.of(context).persistenceFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(conversationsEncryptedProvider)) return widget.child;
    final RecoveryService service = ref.watch(recoveryCodeServiceProvider);
    if (service.isConfigured || service.isSkipped) {
      return widget.child;
    }

    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Icon(
                    Icons.key_outlined,
                    size: 40,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.recoveryCodeTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.recoveryCodeBody,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    // The line breaks are for the eye only: the screen reader
                    // gets the raw code from the label, not the wrapped
                    // display, so the breaks are never read as characters.
                    child: Semantics(
                      label: _code,
                      child: ExcludeSemantics(
                        child: SelectableText(
                          _displayCode(_code),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontFamily: 'monospace',
                            height: 1.6,
                            letterSpacing: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child:
                        _saving
                            ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                            : Text(l10n.recoveryCodeSaved),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _copy,
                    child: Text(l10n.recoveryCodeCopy),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _skip,
                    child: Text(l10n.recoveryCodeSkip),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.recoveryCodeSkipWarning,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
