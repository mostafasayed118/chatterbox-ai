import 'dart:typed_data';

import 'package:chat_ai_app/core/presentation/clipboard/clipboard_service.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/recovery/data/recovery_code_service.dart';
import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/recovery/presentation/providers/recovery_providers.dart';
import 'package:chat_ai_app/features/recovery/presentation/widgets/recovery_code_block.dart';
import 'package:chat_ai_app/features/recovery/presentation/widgets/recovery_code_tile.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/l10n.dart';

class _FakeClipboard implements ClipboardService {
  String? last;

  @override
  Future<bool> setText(String text) async {
    last = text;
    return true;
  }
}

/// A service whose generated code is known to the test.
class _FixedCodeService extends RecoveryCodeService {
  _FixedCodeService({
    required super.cipher,
    required super.preferences,
    required super.keyWrap,
    required this.code,
  });

  final String code;

  @override
  String generateCode() => code;
}

/// A preferences fake whose writes are always refused.
class _RefusingPreferences implements SharedPreferences {
  _RefusingPreferences(this.values);

  final Map<String, Object> values;

  @override
  Object? get(String key) => values[key];

  @override
  String? getString(String key) => values[key] as String?;

  @override
  bool? getBool(String key) => values[key] as bool?;

  @override
  Set<String> getKeys() => Set<String>.from(values.keys);

  @override
  bool containsKey(String key) => values.containsKey(key);

  @override
  Future<bool> setString(String key, String value) async => false;

  @override
  Future<bool> setBool(String key, bool value) async => false;

  @override
  Future<bool> remove(String key) async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Uint8List key([int seed = 0]) => Uint8List.fromList(<int>[
    for (var i = 0; i < 32; i++) (i * 7 + seed) & 0xff,
  ]);

  final KeyWrap wrap = KeyWrap(iterations: 7, offloadKdf: false);

  Future<SharedPreferences> mockPreferences([
    Map<String, Object> values = const <String, Object>{},
  ]) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  Future<void> pumpTile(
    WidgetTester tester, {
    required SharedPreferences prefs,
    required ConversationCipher? cipher,
    RecoveryCodeService? service,
    ClipboardService? clipboard,
    Size size = const Size(800, 600),
    double textScaler = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final RecoveryCodeService active =
        service ??
        RecoveryCodeService(cipher: cipher, preferences: prefs, keyWrap: wrap);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          conversationsEncryptedProvider.overrideWithValue(cipher != null),
          recoveryCodeServiceProvider.overrideWithValue(active),
          clipboardServiceProvider.overrideWithValue(
            clipboard ?? _FakeClipboard(),
          ),
        ],
        child: MaterialApp(
          theme: lightModeTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder:
                (BuildContext context) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(textScaler)),
                  // The tile lives in the settings list; host it the same way
                  // so a tall text scale can scroll instead of overflow.
                  child: Scaffold(
                    body: ListView(
                      children: const <Widget>[RecoveryCodeTile()],
                    ),
                  ),
                ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The service's code, recovered from the block's rendered groups.
  String displayedCode(WidgetTester tester) => tester
      .widgetList<Text>(
        find.descendant(
          of: find.byType(RecoveryCodeBlock),
          matching: find.byType(Text),
        ),
      )
      .map((Text text) => text.data!)
      .join('-');

  testWidgets('is hidden when conversations are not encrypted', (tester) async {
    final prefs = await mockPreferences();

    await pumpTile(tester, prefs: prefs, cipher: null);

    expect(find.text(enL10n.settingsRecovery), findsNothing);
    expect(find.text(enL10n.settingsRecoverySetUp), findsNothing);
    expect(
      find.byType(Divider),
      findsNothing,
      reason: 'a hidden tile must not leave its section rule behind',
    );
  });

  testWidgets('owns the rule that introduces it', (tester) async {
    final prefs = await mockPreferences();
    await pumpTile(
      tester,
      prefs: prefs,
      cipher: ConversationCipher(key()),
      size: const Size(360, 640),
    );

    final Finder rule = find.byType(Divider);
    expect(rule, findsOneWidget);
    expect(tester.widget<Divider>(rule).height, 32);
    expect(
      tester.getSize(rule).width,
      360,
      reason: 'the rule spans the row it separates',
    );
    expect(
      tester.getRect(rule).bottom,
      lessThanOrEqualTo(tester.getRect(find.text(enL10n.settingsRecovery)).top),
      reason:
          'the tile carries the hairline that separates it from the tile '
          'above',
    );
  });

  testWidgets('setup writes an envelope that opens with the shown code', (
    tester,
  ) async {
    final prefs = await mockPreferences();
    final active = ConversationCipher(key());

    await pumpTile(tester, prefs: prefs, cipher: active);

    expect(find.text(enL10n.settingsRecovery), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeSkipWarning), findsOneWidget);
    expect(find.text(enL10n.settingsRecoverySetUp), findsOneWidget);

    await tester.tap(find.text(enL10n.settingsRecoverySetUp));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    final String code = displayedCode(tester);
    expect(
      code,
      matches(RegExp(r'^[0-9A-HJKMNP-TV-Z]{4}(-[0-9A-HJKMNP-TV-Z]{4}){12}$')),
    );

    await tester.tap(find.text(enL10n.recoveryCodeSaved));
    await tester.pumpAndSettle();

    final String? wrapped = prefs.getString(RecoveryCodeStore.wrappedKey);
    expect(wrapped, isNotNull);
    expect(wrap.unwrap(wrapped!, code), active.key);
    expect(find.text(enL10n.settingsRecoveryConfigured), findsOneWidget);
    expect(
      prefs.getKeys().map(prefs.get).whereType<String>().join(),
      isNot(contains(normalizeRecoveryCode(code))),
      reason: 'the code itself must never be persisted',
    );

    await tester.tap(find.text(enL10n.done));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(enL10n.settingsRecoveryConfigured), findsOneWidget);
    expect(find.text(enL10n.settingsRecoveryRegenerate), findsOneWidget);
  });

  testWidgets(
    'regenerating replaces the envelope and invalidates the old code',
    (tester) async {
      final active = ConversationCipher(key());
      final String oldCode = generateRecoveryCode();
      final String oldEnvelope = wrap.wrap(active.key, oldCode);
      final prefs = await mockPreferences(<String, Object>{
        RecoveryCodeStore.wrappedKey: oldEnvelope,
      });

      await pumpTile(tester, prefs: prefs, cipher: active);

      expect(find.text(enL10n.settingsRecoveryConfigured), findsOneWidget);
      expect(find.text(enL10n.settingsRecoveryRegenerate), findsOneWidget);

      await tester.tap(find.text(enL10n.settingsRecoveryRegenerate));
      await tester.pumpAndSettle();

      final String freshCode = displayedCode(tester);
      expect(freshCode, isNot(oldCode));

      await tester.tap(find.text(enL10n.recoveryCodeSaved));
      await tester.pumpAndSettle();

      final String? wrapped = prefs.getString(RecoveryCodeStore.wrappedKey);
      expect(wrapped, isNotNull);
      expect(wrapped, isNot(oldEnvelope));
      expect(wrap.unwrap(wrapped!, freshCode), active.key);
      expect(
        wrap.unwrap(wrapped, oldCode),
        isNull,
        reason: 'the previous code must stop opening the envelope',
      );
    },
  );

  testWidgets('the dialog offers copy for the displayed code', (tester) async {
    final prefs = await mockPreferences();
    final clipboard = _FakeClipboard();

    await pumpTile(
      tester,
      prefs: prefs,
      cipher: ConversationCipher(key()),
      clipboard: clipboard,
    );
    await tester.tap(find.text(enL10n.settingsRecoverySetUp));
    await tester.pumpAndSettle();
    final String code = displayedCode(tester);

    await tester.tap(find.text(enL10n.recoveryCodeCopy));
    await tester.pump();

    expect(clipboard.last, code);
    expect(find.text(enL10n.recoveryCodeCopied), findsOneWidget);
  });

  testWidgets('a refused write keeps the dialog and the old envelope', (
    tester,
  ) async {
    final active = ConversationCipher(key());
    final String oldCode = generateRecoveryCode();
    final String oldEnvelope = wrap.wrap(active.key, oldCode);
    final refusing = _RefusingPreferences(<String, Object>{
      RecoveryCodeStore.wrappedKey: oldEnvelope,
    });

    await pumpTile(tester, prefs: refusing, cipher: active);

    await tester.tap(find.text(enL10n.settingsRecoveryRegenerate));
    await tester.pumpAndSettle();
    await tester.tap(find.text(enL10n.recoveryCodeSaved));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text(enL10n.persistenceFailed), findsOneWidget);
    expect(
      refusing.getString(RecoveryCodeStore.wrappedKey),
      oldEnvelope,
      reason: 'a refused write must not replace a working envelope',
    );
  });

  testWidgets('the action is fully on screen at 360dp', (tester) async {
    final prefs = await mockPreferences();
    await pumpTile(
      tester,
      prefs: prefs,
      cipher: ConversationCipher(key()),
      size: const Size(360, 640),
    );

    expect(
      find.byType(ListTile),
      findsNothing,
      reason: 'the action must not ride a ListTile trailing slot',
    );

    final ThemeData theme = Theme.of(
      tester.element(find.byType(RecoveryCodeTile)),
    );
    final Text title = tester.widget<Text>(find.text(enL10n.settingsRecovery));
    expect(title.style?.fontSize, theme.textTheme.titleMedium?.fontSize);
    expect(title.style?.fontWeight, theme.textTheme.titleMedium?.fontWeight);
    expect(tester.widget<Icon>(find.byIcon(Icons.key_outlined)).size, 20);

    final Text status = tester.widget<Text>(
      find.text(enL10n.recoveryCodeSkipWarning),
    );
    expect(
      status.style?.color,
      theme.colorScheme.onSurfaceVariant,
      reason: 'a status line is ink, not a link',
    );

    final Rect action = tester.getRect(find.text(enL10n.settingsRecoverySetUp));
    expect(action.left, greaterThanOrEqualTo(0));
    expect(action.right, lessThanOrEqualTo(360));
    expect(tester.takeException(), isNull);
  });

  testWidgets('lays out at 360dp and textScaler 2.0 without overflow', (
    tester,
  ) async {
    final prefs = await mockPreferences();
    await pumpTile(
      tester,
      prefs: prefs,
      cipher: ConversationCipher(key()),
      size: const Size(360, 640),
      textScaler: 2,
    );
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text(enL10n.settingsRecoverySetUp));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final Rect action = tester.getRect(find.text(enL10n.settingsRecoverySetUp));
    expect(action.left, greaterThanOrEqualTo(0));
    expect(action.right, lessThanOrEqualTo(360));
  });

  testWidgets('the setup dialog keeps every code group whole at 360dp', (
    tester,
  ) async {
    const String code =
        'ABCD-EFGH-JKMN-PQRS-TVWX-YZ01-2345-6789-ABCD-EFGH-JKMN-PQRS-TVWX';
    final List<String> expectedGroups = code.split('-');
    expect(expectedGroups, hasLength(13));

    for (final double textScale in <double>[1, 2]) {
      final prefs = await mockPreferences();
      final service = _FixedCodeService(
        cipher: ConversationCipher(key()),
        preferences: prefs,
        keyWrap: wrap,
        code: code,
      );
      await pumpTile(
        tester,
        prefs: prefs,
        cipher: service.cipher,
        service: service,
        size: const Size(360, 640),
        textScaler: textScale,
      );

      await tester.tap(find.text(enL10n.settingsRecoverySetUp));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        tester.takeException(),
        isNull,
        reason: 'the dialog must not overflow at scale $textScale',
      );

      final List<String> groups =
          tester
              .widgetList<Text>(
                find.descendant(
                  of: find.byType(RecoveryCodeBlock),
                  matching: find.byType(Text),
                ),
              )
              .map((Text text) => text.data!)
              .toList();
      expect(
        groups,
        expectedGroups,
        reason:
            'every 4-character group is one Text box at scale $textScale, so '
            'a group can never be split across lines',
      );
      expect(groups.join('-'), code);

      await tester.tap(find.text(enL10n.cancel));
      await tester.pumpAndSettle();
    }
  });
}
