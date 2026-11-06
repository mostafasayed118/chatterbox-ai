import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/domain/context_budget.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/core/ui/feedback.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Every remaining AI control the app exposes, in one form.
class AdvancedSettingsScreen extends ConsumerStatefulWidget {
  const AdvancedSettingsScreen({super.key});

  @override
  ConsumerState<AdvancedSettingsScreen> createState() =>
      _AdvancedSettingsScreenState();
}

class _AdvancedSettingsScreenState
    extends ConsumerState<AdvancedSettingsScreen> {
  final TextEditingController _contextBudget = TextEditingController();
  final TextEditingController _maxTokens = TextEditingController();
  final TextEditingController _temperature = TextEditingController();
  final TextEditingController _topP = TextEditingController();
  final TextEditingController _seed = TextEditingController();
  final TextEditingController _stop = TextEditingController();
  final TextEditingController _timeout = TextEditingController();
  final TextEditingController _retries = TextEditingController();
  final TextEditingController _maxInput = TextEditingController();
  final TextEditingController _systemPromptMax = TextEditingController();
  final TextEditingController _attachmentsPerMessage = TextEditingController();
  final TextEditingController _maxAttachmentMb = TextEditingController();
  final TextEditingController _totalAttachmentMb = TextEditingController();
  final TextEditingController _textFileMb = TextEditingController();
  final TextEditingController _pdfOcrPages = TextEditingController();
  final TextEditingController _imageMaxDimension = TextEditingController();
  final TextEditingController _transcriptionModel = TextEditingController();
  final TextEditingController _transcriptionLanguage = TextEditingController();
  final TextEditingController _videoFrames = TextEditingController();

  ContextPolicy _policy = ContextPolicy.auto;
  bool _showTrimNotice = true;
  bool _loaded = false;
  bool _saving = false;
  final Map<String, String?> _errors = <String, String?>{};

  @override
  void dispose() {
    for (final controller in <TextEditingController>[
      _contextBudget,
      _maxTokens,
      _temperature,
      _topP,
      _seed,
      _stop,
      _timeout,
      _retries,
      _maxInput,
      _systemPromptMax,
      _attachmentsPerMessage,
      _maxAttachmentMb,
      _totalAttachmentMb,
      _textFileMb,
      _pdfOcrPages,
      _imageMaxDimension,
      _transcriptionModel,
      _transcriptionLanguage,
      _videoFrames,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _apply(AdvancedSettings settings) {
    _contextBudget.text = '${settings.contextBudgetTokens}';
    _maxTokens.text = '${settings.maxTokens}';
    _temperature.text = settings.temperature?.toString() ?? '';
    _topP.text = settings.topP?.toString() ?? '';
    _seed.text = settings.seed?.toString() ?? '';
    _stop.text = settings.stop.join('\n');
    _timeout.text = '${settings.requestTimeoutSeconds}';
    _retries.text = '${settings.retryAttempts}';
    _maxInput.text = '${settings.maxInputChars}';
    _systemPromptMax.text = '${settings.systemPromptMaxChars}';
    _attachmentsPerMessage.text = '${settings.attachmentsPerMessage}';
    _maxAttachmentMb.text = '${_toMb(settings.maxAttachmentBytes)}';
    _totalAttachmentMb.text = '${_toMb(settings.totalAttachmentBytes)}';
    _textFileMb.text = '${_toMb(settings.textFileBytes)}';
    _pdfOcrPages.text = '${settings.pdfOcrPages}';
    _imageMaxDimension.text = '${settings.imageMaxDimension}';
    _transcriptionModel.text = settings.transcriptionModel;
    _transcriptionLanguage.text = settings.transcriptionLanguage;
    _videoFrames.text = '${settings.videoFrames}';
    _policy = settings.contextPolicy;
    _showTrimNotice = settings.showTrimNotice;
  }

  int _toMb(int bytes) => bytes ~/ (1024 * 1024);

  int _toBytes(int megabytes) => megabytes * 1024 * 1024;

  int? _int(AppLocalizations l10n, String key, String raw, int min, int max) {
    final int? value = int.tryParse(raw.trim());
    if (value == null) {
      _errors[key] = l10n.advancedInvalidNumber;
      return null;
    }
    if (value < min || value > max) {
      _errors[key] = l10n.advancedOutOfRange('$min', '$max');
      return null;
    }
    _errors[key] = null;
    return value;
  }

  int? _timeoutValue(AppLocalizations l10n) {
    final int? value = int.tryParse(_timeout.text.trim());
    if (value == null) {
      _errors['timeout'] = l10n.advancedInvalidNumber;
      return null;
    }
    if (value == 0) {
      _errors['timeout'] = null;
      return 0;
    }
    if (value < 30 || value > 1800) {
      _errors['timeout'] = l10n.advancedOutOfRange('30', '1800');
      return null;
    }
    _errors['timeout'] = null;
    return value;
  }

  double? _optionalDouble(
    AppLocalizations l10n,
    String key,
    String raw,
    String min,
    String max,
  ) {
    final String text = raw.trim();
    if (text.isEmpty) {
      _errors[key] = null;
      return null;
    }
    final double? value = double.tryParse(text.replaceAll(',', '.'));
    if (value == null) {
      _errors[key] = l10n.advancedInvalidNumber;
      return null;
    }
    if (value < double.parse(min) || value > double.parse(max)) {
      _errors[key] = l10n.advancedOutOfRange(min, max);
      return null;
    }
    _errors[key] = null;
    return value;
  }

  int? _optionalInt(AppLocalizations l10n, String key, String raw) {
    final String text = raw.trim();
    if (text.isEmpty) {
      _errors[key] = null;
      return null;
    }
    final int? value = int.tryParse(text);
    _errors[key] = value == null ? l10n.advancedInvalidNumber : null;
    return value;
  }

  /// Builds the settings from the fields, or null after recording the errors.
  AdvancedSettings? _collect(AppLocalizations l10n) {
    _errors.clear();
    final int? contextBudget = _int(
      l10n,
      'context',
      _contextBudget.text,
      4000,
      1000000,
    );
    final int? maxTokens = _int(l10n, 'maxTokens', _maxTokens.text, 1, 131072);
    final int? timeout = _timeoutValue(l10n);
    final int? retries = _int(l10n, 'retries', _retries.text, 0, 5);
    final int? maxInput = _int(l10n, 'maxInput', _maxInput.text, 8000, 2000000);
    final int? systemPromptMax = _int(
      l10n,
      'systemPromptMax',
      _systemPromptMax.text,
      4000,
      500000,
    );
    final int? attachmentsPerMessage = _int(
      l10n,
      'attachmentsPerMessage',
      _attachmentsPerMessage.text,
      1,
      20,
    );
    final int? maxAttachmentMb = _int(
      l10n,
      'maxAttachmentMb',
      _maxAttachmentMb.text,
      1,
      100,
    );
    final int? totalAttachmentMb = _int(
      l10n,
      'totalAttachmentMb',
      _totalAttachmentMb.text,
      5,
      200,
    );
    final int? textFileMb = _int(l10n, 'textFileMb', _textFileMb.text, 1, 50);
    final int? pdfOcrPages = _int(
      l10n,
      'pdfOcrPages',
      _pdfOcrPages.text,
      1,
      30,
    );
    final int? imageMaxDimension = _int(
      l10n,
      'imageMaxDimension',
      _imageMaxDimension.text,
      512,
      4096,
    );
    final String transcriptionModel = _transcriptionModel.text.trim();
    final String transcriptionLanguage = _transcriptionLanguage.text.trim();
    final int? videoFrames = _int(l10n, 'videoFrames', _videoFrames.text, 1, 6);
    final double? temperature = _optionalDouble(
      l10n,
      'temperature',
      _temperature.text,
      '0',
      '2',
    );
    final double? topP = _optionalDouble(l10n, 'topP', _topP.text, '0', '1');
    final int? seed = _optionalInt(l10n, 'seed', _seed.text);
    final List<String> stop = <String>[
      for (final String line in _stop.text.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ];
    if (stop.length > 4) _errors['stop'] = l10n.advancedTooManyStop;

    if (_errors.values.any((String? error) => error != null)) return null;
    return AdvancedSettings(
      contextPolicy: _policy,
      contextBudgetTokens: contextBudget!,
      maxTokens: maxTokens!,
      temperature: temperature,
      topP: topP,
      seed: seed,
      stop: stop,
      requestTimeoutSeconds: timeout!,
      retryAttempts: retries!,
      maxInputChars: maxInput!,
      systemPromptMaxChars: systemPromptMax!,
      showTrimNotice: _showTrimNotice,
      attachmentsPerMessage: attachmentsPerMessage!,
      maxAttachmentBytes: _toBytes(maxAttachmentMb!),
      totalAttachmentBytes: _toBytes(totalAttachmentMb!),
      textFileBytes: _toBytes(textFileMb!),
      pdfOcrPages: pdfOcrPages!,
      imageMaxDimension: imageMaxDimension!,
      transcriptionModel: transcriptionModel,
      transcriptionLanguage: transcriptionLanguage,
      videoFrames: videoFrames!,
    ).validated();
  }

  Future<void> _save() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AdvancedSettings? settings = _collect(l10n);
    setState(() {});
    if (settings == null) return;

    setState(() => _saving = true);
    final bool saved = await ref
        .read(advancedSettingsProvider.notifier)
        .save(settings);
    if (!mounted) return;
    setState(() => _saving = false);
    showToast(context, saved ? l10n.advancedSaved : l10n.advancedSaveFailed);
  }

  Future<void> _reset() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _saving = true);
    final bool saved =
        await ref.read(advancedSettingsProvider.notifier).reset();
    if (!mounted) return;
    final AdvancedSettings? settings = ref.read(advancedSettingsProvider).value;
    setState(() {
      _saving = false;
      _errors.clear();
      if (settings != null) _apply(settings);
    });
    showToast(
      context,
      saved ? l10n.advancedResetDone : l10n.advancedSaveFailed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<AdvancedSettings> settings = ref.watch(
      advancedSettingsProvider,
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.advancedSettingsTitle)),
      body: SafeArea(
        top: false,
        bottom: false,
        child: ContentWidth(
          maxWidth: AppContentWidth.settings,
          child: settings.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error:
                (Object error, StackTrace stackTrace) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      l10n.advancedLoadFailed,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            data: (AdvancedSettings value) {
              if (!_loaded) {
                _loaded = true;
                _apply(value);
              }
              return ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  16 + MediaQuery.paddingOf(context).bottom,
                ),
                children: <Widget>[
                  _section(l10n.advancedContextSection),
                  _policyRow(l10n),
                  const SizedBox(height: 12),
                  _numberField(
                    l10n,
                    key: 'context',
                    controller: _contextBudget,
                    label: l10n.advancedContextBudget,
                    helper: l10n.advancedContextPolicyHelp,
                  ),
                  const Divider(height: 32),
                  _section(l10n.advancedGenerationSection),
                  _numberField(
                    l10n,
                    key: 'maxTokens',
                    controller: _maxTokens,
                    label: l10n.advancedMaxTokens,
                  ),
                  const SizedBox(height: 12),
                  _numberField(
                    l10n,
                    key: 'temperature',
                    controller: _temperature,
                    label: l10n.advancedTemperature,
                    helper: l10n.advancedTemperatureHelp,
                  ),
                  const SizedBox(height: 12),
                  _numberField(
                    l10n,
                    key: 'topP',
                    controller: _topP,
                    label: l10n.advancedTopP,
                    helper: l10n.advancedTopPHelp,
                  ),
                  const SizedBox(height: 12),
                  _numberField(
                    l10n,
                    key: 'seed',
                    controller: _seed,
                    label: l10n.advancedSeed,
                    helper: l10n.advancedSeedHelp,
                  ),
                  const SizedBox(height: 12),
                  _numberField(
                    l10n,
                    key: 'stop',
                    controller: _stop,
                    label: l10n.advancedStop,
                    helper: l10n.advancedStopHelp,
                    lines: 3,
                  ),
                  const Divider(height: 32),
                  _section(l10n.advancedNetworkSection),
                  _numberField(
                    l10n,
                    key: 'timeout',
                    controller: _timeout,
                    label: l10n.advancedTimeout,
                    helper: l10n.advancedTimeoutHelp,
                  ),
                  const SizedBox(height: 12),
                  _numberField(
                    l10n,
                    key: 'retries',
                    controller: _retries,
                    label: l10n.advancedRetries,
                    helper: l10n.advancedRetriesHelp,
                  ),
                  const Divider(height: 32),
                  _section(l10n.advancedInputSection),
                  _numberField(
                    l10n,
                    key: 'maxInput',
                    controller: _maxInput,
                    label: l10n.advancedMaxInput,
                  ),
                  const SizedBox(height: 12),
                  _numberField(
                    l10n,
                    key: 'systemPromptMax',
                    controller: _systemPromptMax,
                    label: l10n.advancedSystemPromptMax,
                  ),
                  const Divider(height: 32),
                  _section(l10n.advancedAttachmentsSection),
                  _numberField(
                    l10n,
                    key: 'attachmentsPerMessage',
                    controller: _attachmentsPerMessage,
                    label: l10n.advancedAttachmentsPerMessage,
                  ),
                  const SizedBox(height: 12),
                  _numberField(
                    l10n,
                    key: 'maxAttachmentMb',
                    controller: _maxAttachmentMb,
                    label: l10n.advancedMaxAttachmentMb,
                  ),
                  const SizedBox(height: 12),
                  _numberField(
                    l10n,
                    key: 'totalAttachmentMb',
                    controller: _totalAttachmentMb,
                    label: l10n.advancedTotalAttachmentMb,
                  ),
                  const SizedBox(height: 12),
                  _numberField(
                    l10n,
                    key: 'textFileMb',
                    controller: _textFileMb,
                    label: l10n.advancedTextFileMb,
                  ),
                  const SizedBox(height: 12),
                  _numberField(
                    l10n,
                    key: 'pdfOcrPages',
                    controller: _pdfOcrPages,
                    label: l10n.advancedPdfOcrPages,
                  ),
                  const SizedBox(height: 12),
                  _numberField(
                    l10n,
                    key: 'imageMaxDimension',
                    controller: _imageMaxDimension,
                    label: l10n.advancedImageMaxDimension,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('advanced-transcriptionModel'),
                    controller: _transcriptionModel,
                    decoration: InputDecoration(
                      labelText: l10n.advancedTranscriptionModel,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('advanced-transcriptionLanguage'),
                    controller: _transcriptionLanguage,
                    decoration: InputDecoration(
                      labelText: l10n.advancedTranscriptionLanguage,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _numberField(
                    l10n,
                    key: 'videoFrames',
                    controller: _videoFrames,
                    label: l10n.advancedVideoFrames,
                  ),
                  const Divider(height: 32),
                  _section(l10n.advancedDisplaySection),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.advancedShowTrimNotice),
                    value: _showTrimNotice,
                    onChanged:
                        (bool value) => setState(() => _showTrimNotice = value),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const Key('advanced-save'),
                    onPressed: _saving ? null : () => unawaited(_save()),
                    child: Text(
                      _saving ? l10n.advancedSaving : l10n.advancedSave,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    key: const Key('advanced-reset'),
                    onPressed: _saving ? null : () => unawaited(_reset()),
                    child: Text(l10n.advancedReset),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(title, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _policyRow(AppLocalizations l10n) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            l10n.advancedContextPolicy,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        DropdownButtonHideUnderline(
          child: DropdownButton<ContextPolicy>(
            value: _policy,
            items: <DropdownMenuItem<ContextPolicy>>[
              for (final ContextPolicy policy in ContextPolicy.values)
                DropdownMenuItem<ContextPolicy>(
                  value: policy,
                  child: Text(switch (policy) {
                    ContextPolicy.auto => l10n.advancedContextPolicyAuto,
                    ContextPolicy.full => l10n.advancedContextPolicyFull,
                    ContextPolicy.custom => l10n.advancedContextPolicyCustom,
                  }),
                ),
            ],
            onChanged: (ContextPolicy? policy) {
              if (policy != null) setState(() => _policy = policy);
            },
          ),
        ),
      ],
    );
  }

  Widget _numberField(
    AppLocalizations l10n, {
    required String key,
    required TextEditingController controller,
    required String label,
    String? helper,
    int lines = 1,
  }) {
    return TextField(
      key: Key('advanced-$key'),
      controller: controller,
      minLines: lines,
      maxLines: lines,
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperMaxLines: 3,
        errorText: _errors[key],
      ),
    );
  }
}
