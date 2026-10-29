import 'dart:async';
import 'dart:typed_data';

import 'package:chat_ai_app/core/presentation/clipboard/clipboard_service.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/recovery/data/recovery_code_service.dart';
import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/recovery/presentation/providers/recovery_providers.dart';
import 'package:chat_ai_app/features/recovery/presentation/screens/recovery_code_gate.dart';
import 'package:chat_ai_app/features/recovery/presentation/widgets/recovery_code_block.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations_ar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/l10n.dart';

class _FakeClipboard implements ClipboardService {
  bool result = true;
  String? last;

  @override
  Future<bool> setText(String text) async {
    if (!result) return false;
    last = text;
    return true;
  }
}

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

class _GatedRecoveryCodeService extends RecoveryCodeService {
  _GatedRecoveryCodeService({
    required super.cipher,
    required super.preferences,
    required super.keyWrap,
  });

  final Completer<void> gate = Completer<void>();
  int configureCalls = 0;

  @override
  Future<bool> configure(String code) async {
    configureCalls++;
    await gate.future;
    return super.configure(code);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Uint8List key([int seed = 0]) => Uint8List.fromList(<int>[
    for (var i = 0; i < 32; i++) (i * 5 + seed) & 0xff,
  ]);

  Future<SharedPreferences> mockPreferences([
    Map<String, Object> values = const <String, Object>{},
  ]) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  Future<ConversationCipher> pumpGate(
    WidgetTester tester, {
    required SharedPreferences prefs,
    ConversationCipher? cipher,
    RecoveryCodeService? service,
    ClipboardService? clipboard,
    Locale? locale,
    double textScale = 1,
  }) async {
    final ConversationCipher active = cipher ?? ConversationCipher(key());
    final RecoveryCodeService activeService =
        service ??
        RecoveryCodeService(
          cipher: active,
          preferences: prefs,
          keyWrap: KeyWrap(iterations: 7, offloadKdf: false),
        );
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          conversationsEncryptedProvider.overrideWithValue(
            activeService.cipher != null,
          ),
          recoveryCodeServiceProvider.overrideWithValue(activeService),
          clipboardServiceProvider.overrideWithValue(
            clipboard ?? _FakeClipboard(),
          ),
        ],
        child: MaterialApp(
          theme: lightModeTheme,
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder:
              (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(textScale)),
                child: RecoveryCodeGate(
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
          home: const Scaffold(body: Text('app-content')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return active;
  }

  /// The group texts the shared block rendered, in tree order.
  List<String> renderedGroups(WidgetTester tester) =>
      tester
          .widgetList<Text>(
            find.descendant(
              of: find.byType(RecoveryCodeBlock),
              matching: find.byType(Text),
            ),
          )
          .map((Text text) => text.data!)
          .toList();

  /// The service's code, recovered from what the screen shows.
  ///
  /// The block renders one [Text] per 4-character group; joining those groups
  /// with the code's own hyphen gives back the raw code, which is what a screen
  /// reader must announce and what the clipboard gets.
  Future<String> shownCode(WidgetTester tester) async {
    final String raw = renderedGroups(tester).join('-');
    final SemanticsHandle semantics = tester.ensureSemantics();
    try {
      await tester.pump();
      expect(
        find.bySemanticsLabel(raw),
        findsOneWidget,
        reason: 'the raw code, not the wrapped display, is the label',
      );
    } finally {
      semantics.dispose();
    }
    return raw;
  }

  testWidgets('shows a fresh code when no envelope or skip exists', (
    tester,
  ) async {
    final prefs = await mockPreferences();

    await pumpGate(tester, prefs: prefs);

    expect(find.text(enL10n.recoveryCodeTitle), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeBody), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeCopy), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeSaved), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeSkip), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeSkipWarning), findsOneWidget);
    expect(find.text('app-content'), findsNothing);
    final code = await shownCode(tester);
    expect(
      code,
      matches(RegExp(r'^[0-9A-HJKMNP-TV-Z]{4}(-[0-9A-HJKMNP-TV-Z]{4}){12}$')),
    );
  });

  testWidgets('lays the code out in intact groups, monospaced and centred', (
    tester,
  ) async {
    final prefs = await mockPreferences();

    await pumpGate(tester, prefs: prefs);

    final String raw = await shownCode(tester);
    final List<String> groups = renderedGroups(tester);
    expect(groups, hasLength(13));
    expect(
      groups.every((String group) => group.length == 4),
      isTrue,
      reason: 'a group is one whole 4-character block',
    );
    expect(groups.join('-'), raw);

    final Finder groupTexts = find.descendant(
      of: find.byType(RecoveryCodeBlock),
      matching: find.byType(Text),
    );
    final Text first = tester.widget<Text>(groupTexts.first);
    final TextStyle style = first.style!;
    expect(style.fontFamily, 'monospace');
    expect(style.fontSize, 16);
    expect(style.height, 1.6);
    expect(style.letterSpacing, 2);
    expect(first.textAlign, TextAlign.center);

    final Wrap wrap = tester.widget<Wrap>(
      find.descendant(
        of: find.byType(RecoveryCodeBlock),
        matching: find.byType(Wrap),
      ),
    );
    expect(wrap.alignment, WrapAlignment.center);
    expect(wrap.spacing, 10);
    expect(wrap.runSpacing, 6);
  });

  testWidgets('in Arabic the rendered groups read in code order', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpGate(
      tester,
      prefs: await mockPreferences(),
      locale: const Locale('ar'),
    );

    final String raw = await shownCode(tester);
    final Finder groupTexts = find.descendant(
      of: find.byType(RecoveryCodeBlock),
      matching: find.byType(Text),
    );
    expect(groupTexts, findsNWidgets(13));

    // Tree order is code order; the rects say where each group was painted.
    final List<Rect> rects = <Rect>[
      for (int i = 0; i < 13; i++) tester.getRect(groupTexts.at(i)),
    ];
    final List<String> groups = <String>[
      for (int i = 0; i < 13; i++) tester.widget<Text>(groupTexts.at(i)).data!,
    ];
    // The order a reader's eye follows: top to bottom, left to right within a
    // run.
    final List<int> readingOrder = List<int>.generate(13, (int i) => i)
      ..sort((int a, int b) {
        final int byTop = rects[a].top.compareTo(rects[b].top);
        return byTop != 0 ? byTop : rects[a].left.compareTo(rects[b].left);
      });

    expect(
      readingOrder.map((int i) => groups[i]).join('-'),
      raw,
      reason: 'an RTL locale must not mirror the runs into reverse order',
    );

    expect(
      rects[0].top,
      rects[1].top,
      reason: 'the first two groups share a run at 360x640',
    );
    expect(
      rects[0].left,
      lessThan(rects[1].left),
      reason: 'the first group sits left of the second, not right of it',
    );
  });

  testWidgets('the primary action fits a 360x640 screen without scrolling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpGate(tester, prefs: await mockPreferences());

    expect(tester.takeException(), isNull);
    final Rect button = tester.getRect(
      find.widgetWithText(FilledButton, enL10n.recoveryCodeSaved),
    );
    expect(
      button.top,
      greaterThanOrEqualTo(0),
      reason: '"I saved it" must start on screen',
    );
    expect(
      button.bottom,
      lessThanOrEqualTo(640),
      reason: '"I saved it" must be tappable without scrolling',
    );
    expect(button.height, greaterThanOrEqualTo(52));
  });

  testWidgets('a 2.0 text scale in Arabic does not overflow at 320dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpGate(
      tester,
      prefs: await mockPreferences(),
      locale: const Locale('ar'),
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
    expect(find.text(AppLocalizationsAr().recoveryCodeTitle), findsOneWidget);
    expect(find.byType(RecoveryCodeBlock), findsOneWidget);
  });

  testWidgets('confirm stores an envelope and reveals the app', (tester) async {
    final prefs = await mockPreferences();
    final active = await pumpGate(tester, prefs: prefs);
    final code = await shownCode(tester);

    await tester.tap(find.text(enL10n.recoveryCodeSaved));
    await tester.pumpAndSettle();

    expect(find.text('app-content'), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeTitle), findsNothing);
    final wrapped = prefs.getString(RecoveryCodeStore.wrappedKey);
    expect(wrapped, isNotNull);
    expect(
      KeyWrap(iterations: 7).unwrap(wrapped!, code),
      active.key,
      reason: 'the envelope must open with the displayed code',
    );
    final persisted = prefs.getKeys().map(prefs.get).whereType<String>().join();
    final compact = normalizeRecoveryCode(code)!;
    expect(
      persisted,
      isNot(contains(code)),
      reason: 'the grouped code must never be persisted',
    );
    expect(
      persisted,
      isNot(contains(compact)),
      reason: 'the canonical code must never be persisted',
    );
    expect(
      persisted.toLowerCase(),
      isNot(contains(compact.toLowerCase())),
      reason: 'no casing/spelling variant may be persisted',
    );
  });

  testWidgets('skip stores the decision and reveals the app', (tester) async {
    final prefs = await mockPreferences();

    await pumpGate(tester, prefs: prefs);
    await tester.tap(find.text(enL10n.recoveryCodeSkip));
    await tester.pumpAndSettle();

    expect(find.text('app-content'), findsOneWidget);
    expect(prefs.getBool(RecoveryCodeStore.skippedKey), isTrue);
    expect(prefs.getString(RecoveryCodeStore.wrappedKey), isNull);
  });

  testWidgets('an existing envelope hides the gate', (tester) async {
    final prefs = await mockPreferences(<String, Object>{
      RecoveryCodeStore.wrappedKey: '{"v":1}',
    });

    await pumpGate(tester, prefs: prefs);

    expect(find.text('app-content'), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeTitle), findsNothing);
  });

  testWidgets('a previous skip hides the gate', (tester) async {
    final prefs = await mockPreferences(<String, Object>{
      RecoveryCodeStore.skippedKey: true,
    });

    await pumpGate(tester, prefs: prefs);

    expect(find.text('app-content'), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeTitle), findsNothing);
  });

  testWidgets('no cipher (web or plaintext) hides the gate', (tester) async {
    final prefs = await mockPreferences();
    final service = RecoveryCodeService(
      cipher: null,
      preferences: prefs,
      keyWrap: KeyWrap(iterations: 7, offloadKdf: false),
    );

    await pumpGate(tester, prefs: prefs, service: service);

    expect(find.text('app-content'), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeTitle), findsNothing);
  });

  testWidgets('copy writes the displayed code and reports it', (tester) async {
    final prefs = await mockPreferences();
    final clipboard = _FakeClipboard();
    await pumpGate(tester, prefs: prefs, clipboard: clipboard);
    final code = await shownCode(tester);

    await tester.tap(find.text(enL10n.recoveryCodeCopy));
    await tester.pump();

    expect(clipboard.last, code);
    expect(
      clipboard.last,
      isNot(contains('\n')),
      reason: 'the clipboard gets the code, not its line-broken display',
    );
    expect(find.text(enL10n.recoveryCodeCopied), findsOneWidget);
  });

  testWidgets('a refused clipboard write does not claim success', (
    tester,
  ) async {
    final prefs = await mockPreferences();
    final clipboard = _FakeClipboard()..result = false;
    await pumpGate(tester, prefs: prefs, clipboard: clipboard);

    await tester.tap(find.text(enL10n.recoveryCodeCopy));
    await tester.pump();

    expect(find.text(enL10n.recoveryCodeCopied), findsNothing);
    expect(find.text(enL10n.recoveryCodeTitle), findsOneWidget);
  });

  testWidgets('a refused preference write keeps the gate and reports it', (
    tester,
  ) async {
    final prefs = await mockPreferences();
    final refusing = _RefusingPreferences(<String, Object>{});
    final service = RecoveryCodeService(
      cipher: ConversationCipher(key()),
      preferences: refusing,
      keyWrap: KeyWrap(iterations: 7, offloadKdf: false),
    );

    await pumpGate(tester, prefs: prefs, service: service);
    await tester.tap(find.text(enL10n.recoveryCodeSaved));
    await tester.pumpAndSettle();

    expect(find.text(enL10n.recoveryCodeTitle), findsOneWidget);
    expect(find.text(enL10n.persistenceFailed), findsOneWidget);
    expect(find.text('app-content'), findsNothing);
  });

  testWidgets('the gate does not return after a confirmed setup', (
    tester,
  ) async {
    final prefs = await mockPreferences();
    await pumpGate(tester, prefs: prefs);
    await tester.tap(find.text(enL10n.recoveryCodeSaved));
    await tester.pumpAndSettle();
    expect(find.text('app-content'), findsOneWidget);

    await pumpGate(tester, prefs: prefs);

    expect(find.text('app-content'), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeTitle), findsNothing);
  });

  testWidgets('a second tap while saving does not start a second wrap', (
    tester,
  ) async {
    final prefs = await mockPreferences();
    final service = _GatedRecoveryCodeService(
      cipher: ConversationCipher(key()),
      preferences: prefs,
      keyWrap: KeyWrap(iterations: 7, offloadKdf: false),
    );

    await pumpGate(tester, prefs: prefs, service: service);

    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(service.configureCalls, 1);

    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(
      service.configureCalls,
      1,
      reason: 'a double tap must not run two concurrent key wraps',
    );

    service.gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('app-content'), findsOneWidget);
  });
}
