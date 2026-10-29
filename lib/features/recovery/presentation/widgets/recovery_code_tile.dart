import 'package:chat_ai_app/core/presentation/clipboard/clipboard_service.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/recovery/domain/ports/recovery_service.dart';
import 'package:chat_ai_app/features/recovery/presentation/providers/recovery_providers.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Settings entry for the one-time conversation recovery code.
///
/// Hidden when conversations are not encrypted. The tile itself never reads or
/// keeps key bytes: [RecoveryService] wraps the live key and stores only the
/// envelope.
class RecoveryCodeTile extends ConsumerStatefulWidget {
  const RecoveryCodeTile({super.key});

  @override
  ConsumerState<RecoveryCodeTile> createState() => _RecoveryCodeTileState();
}

class _RecoveryCodeTileState extends ConsumerState<RecoveryCodeTile> {
  Future<void> _openDialog() async {
    final RecoveryService service = ref.read(recoveryCodeServiceProvider);
    await showDialog<bool>(
      context: context,
      builder: (_) => _RecoveryCodeSetupDialog(service: service),
    );
    // A save inside the dialog (or a dismissal after one) changes the stored
    // envelope behind this widget's back.
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(conversationsEncryptedProvider)) {
      return const SizedBox.shrink();
    }
    final RecoveryService service = ref.watch(recoveryCodeServiceProvider);

    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final bool configured = service.isConfigured;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // The rule belongs to this tile: when conversations are not encrypted
        // the whole tile is a `SizedBox.shrink` and must not leave a stray
        // hairline behind in the settings list.
        const Divider(height: 32),
        Row(
          children: <Widget>[
            Icon(
              Icons.key_outlined,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                l10n.settingsRecovery,
                style: theme.textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        // Ink, not a link: the status is not actionable and must not read as
        // one.
        Text(
          configured
              ? l10n.settingsRecoveryConfigured
              : l10n.recoveryCodeSkipWarning,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _openDialog,
          child: Text(
            configured
                ? l10n.settingsRecoveryRegenerate
                : l10n.settingsRecoverySetUp,
          ),
        ),
      ],
    );
  }
}

/// Shows one fresh code and stores the envelope only after the user saves it.
class _RecoveryCodeSetupDialog extends ConsumerStatefulWidget {
  const _RecoveryCodeSetupDialog({required this.service});

  final RecoveryService service;

  @override
  ConsumerState<_RecoveryCodeSetupDialog> createState() =>
      _RecoveryCodeSetupDialogState();
}

class _RecoveryCodeSetupDialogState
    extends ConsumerState<_RecoveryCodeSetupDialog> {
  late final String _code;
  bool _saved = false;
  bool _failed = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _code = widget.service.generateCode();
  }

  Future<void> _copy() async {
    final bool copied = await ref.read(clipboardServiceProvider).setText(_code);
    if (!mounted || !copied) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).recoveryCodeCopied),
        ),
      );
  }

  Future<void> _save() async {
    if (_submitting || _saved) return;
    setState(() {
      _submitting = true;
      _failed = false;
    });
    final bool saved = await widget.service.configure(_code);
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _saved = saved;
      _failed = !saved;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return AlertDialog(
      title: Text(l10n.settingsRecovery),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(l10n.recoveryCodeBody, style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                _code,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  letterSpacing: 1.2,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
            if (_saved) ...<Widget>[
              const SizedBox(height: 12),
              // A confirmation, not a link: the brand ink would read as
              // something tappable on the dialog surface.
              Text(
                l10n.settingsRecoveryConfigured,
                style: theme.textTheme.bodyMedium,
              ),
            ],
            if (_failed) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                l10n.persistenceFailed,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(_saved),
          child: Text(_saved ? l10n.done : l10n.cancel),
        ),
        if (!_saved)
          TextButton(onPressed: _copy, child: Text(l10n.recoveryCodeCopy)),
        if (!_saved)
          FilledButton(
            onPressed: _submitting ? null : _save,
            child: Text(l10n.recoveryCodeSaved),
          ),
      ],
    );
  }
}
