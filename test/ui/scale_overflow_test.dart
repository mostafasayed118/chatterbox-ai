import 'dart:typed_data';

import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:chat_ai_app/core/data/keys/key_preferences.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/presentation/clipboard/clipboard_service.dart';
import 'package:chat_ai_app/core/presentation/providers/key_store_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/auth/presentation/screens/onboarding_screen.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/conversations_screen.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/home_screen.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_data_tile.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_migration_tile.dart';
import 'package:chat_ai_app/features/notifications/data/prefs_reminder_store.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/notification_providers.dart';
import 'package:chat_ai_app/features/notifications/presentation/widgets/reminder_settings_tile.dart';
import 'package:chat_ai_app/features/recovery/data/recovery_code_service.dart';
import 'package:chat_ai_app/features/recovery/domain/ports/recovery_service.dart';
import 'package:chat_ai_app/features/recovery/presentation/providers/recovery_providers.dart';
import 'package:chat_ai_app/features/recovery/presentation/screens/recovery_code_gate.dart';
import 'package:chat_ai_app/features/recovery/presentation/widgets/recovery_code_tile.dart';
import 'package:chat_ai_app/features/settings/presentation/screens/settings_screen.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_ai_service.dart';
import '../helpers/fake_notification_platform.dart';
import '../helpers/l10n.dart';

/// The three widths every layout must survive.
const List<Size> _sizes = <Size>[
  Size(320, 640),
  Size(360, 640),
  Size(360, 780),
];

/// The normal scale plus the accessibility worst case.
const List<double> _scales = <double>[1, 2];

class _FakeClipboard implements ClipboardService {
  @override
  Future<bool> setText(String text) async => true;
}

/// The settings composition needs a recovery service even when the probe never
/// opens its dialog; this one reports the unconfigured state.
class _StubRecoveryService implements RecoveryService {
  @override
  bool get isConfigured => false;

  @override
  bool get isSkipped => false;

  @override
  String? get wrapped => null;

  @override
  String generateCode() => 'AAAA-BBBB-CCCC-DDDD';

  @override
  Future<bool> configure(String code) async => true;

  @override
  Future<bool> skip() async => true;
}

/// A chat state with no saved threads.
///
/// The repository always seeds a fresh thread, so the "no conversations yet"
/// branch of the list is only reachable through a state that has none.
class _EmptyChatNotifier extends ChatNotifier {
  @override
  ChatState build() => const ChatState();
}

Uint8List _cipherKey() =>
    Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) (i * 7 + 3) & 0xff]);

/// Makes every pump a brand-new element tree.
///
/// Without it, pumping the same screen twice reuses its `State`, so the
/// onboarding consent would stay checked between two matrix cells and the
/// key-step probe would start from the wrong screen.
int _pumpSerial = 0;

/// Pumps [home] at [size] with [scale] and the provider stack the real app
/// boots with, minus every network and platform port.
///
/// Never touches the network: the AI backend, clipboard and notification
/// platform are fakes, and preferences are in-memory.
Future<void> _pumpSurface(
  WidgetTester tester, {
  required Size size,
  required double scale,
  required Widget home,
  ThemeData? theme,
  FakeAiService? fake,
  bool encrypted = true,
  RecoveryService Function(SharedPreferences prefs)? recoveryService,
  List<Override> overrides = const <Override>[],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;

  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SharedPreferences prefs = await SharedPreferences.getInstance();

  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      sharedPreferencesProvider.overrideWithValue(prefs),
      keyPreferencesProvider.overrideWithValue(KeyPreferences(prefs)),
      conversationStoreProvider.overrideWithValue(
        PrefsConversationStore(prefs),
      ),
      keyStoreProvider.overrideWithValue(MemoryKeyStore()),
      aiServiceProvider.overrideWithValue(
        fake ?? FakeAiService(models: FakeAiService.widgetModels),
      ),
      notificationPlatformProvider.overrideWithValue(
        FakeNotificationPlatform(),
      ),
      reminderStoreProvider.overrideWith(
        (ref) => PrefsReminderStore(ref.watch(sharedPreferencesProvider)),
      ),
      conversationsEncryptedProvider.overrideWithValue(encrypted),
      recoveryCodeServiceProvider.overrideWithValue(
        recoveryService?.call(prefs) ?? _StubRecoveryService(),
      ),
      clipboardServiceProvider.overrideWithValue(_FakeClipboard()),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        key: ValueKey<int>(_pumpSerial++),
        theme: theme ?? lightModeTheme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder:
            (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child ?? const SizedBox.shrink(),
            ),
        home: home,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  // A provider that resolves during the first frames schedules one more
  // rebuild; drain it so the probe ends with no pending timers.
  await tester.pump(const Duration(milliseconds: 1));
  await tester.pump();
}

Future<void> _sendMessage(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.tap(find.byIcon(Icons.send));
  await tester.pump();
  await tester.pump();
}

/// Runs [pump] for every size/scale pair and fails with the pair in the
/// message, so a break names the surface and the viewport it broke on.
Future<void> _runMatrix(
  WidgetTester tester,
  String surface,
  Future<void> Function(WidgetTester tester, Size size, double scale) pump,
) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  for (final Size size in _sizes) {
    for (final double scale in _scales) {
      await pump(tester, size, scale);
      // The riverpod scheduler fires its refresh on a zero-duration timer, and
      // an unfired timer is itself a test failure at teardown.
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(
        tester.takeException(),
        isNull,
        reason:
            '$surface overflows at ${size.width.round()}x'
            '${size.height.round()} (text scale $scale)',
      );
    }
  }
}

Future<void> _homeEmpty(WidgetTester tester, Size size, double scale) async {
  await _pumpSurface(
    tester,
    size: size,
    scale: scale,
    home: const HomeScreen(),
  );
  // The surface really is the empty state.
  expect(find.text(enL10n.emptyTitle), findsOneWidget);
  expect(find.byType(ActionChip), findsNWidgets(3));
}

Future<void> _homeWithUserMessage(
  WidgetTester tester,
  Size size,
  double scale,
) async {
  await _pumpSurface(
    tester,
    size: size,
    scale: scale,
    overrides: <Override>[
      initialChatSnapshotProvider.overrideWithValue((
        conversations: <Conversation>[
          const Conversation(
            id: 'c1',
            title: 'First chat',
            messages: <Message>[
              Message(
                text: 'Explain how the composer keeps its hint on one line',
                role: MessageRole.user,
              ),
            ],
            updatedAtMs: 1,
          ),
        ],
        activeId: 'c1',
      )),
    ],
    home: const HomeScreen(),
  );
  expect(find.textContaining('keeps its hint'), findsOneWidget);
}

Future<void> _homeWithKeyError(
  WidgetTester tester,
  Size size,
  double scale,
) async {
  final FakeAiService fake = FakeAiService(
    models: FakeAiService.widgetModels,
    error: const AiException(AiErrorType.notConfigured, 'no key'),
  );
  await _pumpSurface(
    tester,
    size: size,
    scale: scale,
    fake: fake,
    home: const HomeScreen(),
  );
  await _sendMessage(tester, 'hello');

  // Both fixes this state offers are rendered: Retry and Open settings.
  expect(find.text(enL10n.errorNotConfigured), findsOneWidget);
  expect(find.text(enL10n.retry), findsOneWidget);
  expect(find.text(enL10n.openSettings), findsOneWidget);
}

Future<void> _chatsEmpty(WidgetTester tester, Size size, double scale) async {
  await _pumpSurface(
    tester,
    size: size,
    scale: scale,
    overrides: <Override>[chatProvider.overrideWith(_EmptyChatNotifier.new)],
    home: const ConversationsScreen(),
  );
  expect(find.text(enL10n.noConversations), findsOneWidget);
}

Future<void> _chatsWithTwoRows(
  WidgetTester tester,
  Size size,
  double scale,
) async {
  await _pumpSurface(
    tester,
    size: size,
    scale: scale,
    overrides: <Override>[
      initialChatSnapshotProvider.overrideWithValue((
        conversations: <Conversation>[
          const Conversation(
            id: 'c1',
            title:
                'A very long conversation title that must ellipsise instead '
                'of pushing the row menu off screen',
            messages: <Message>[
              Message(text: 'first turn', role: MessageRole.user),
              Message(text: 'first answer', role: MessageRole.assistant),
            ],
            updatedAtMs: 1700000000000,
          ),
          const Conversation(
            id: 'c2',
            title: 'Second chat',
            messages: <Message>[],
            updatedAtMs: 1700000001000,
          ),
        ],
        activeId: 'c1',
      )),
    ],
    home: const ConversationsScreen(),
  );
  expect(find.byType(ListTile), findsNWidgets(2));
}

Future<void> _settings(WidgetTester tester, Size size, double scale) async {
  await _pumpSurface(
    tester,
    size: size,
    scale: scale,
    home: const SettingsScreen(
      headerTiles: <Widget>[ChatMigrationTile()],
      extraTiles: <Widget>[
        ReminderSettingsTile(),
        RecoveryCodeTile(),
        ChatDataTile(),
      ],
    ),
  );

  // The list only builds what is on screen, so walk it down and back up. Both
  // directions matter: a row can fit while scrolling past and overflow at the
  // other end of its range (focus, sticky headers, scrollUnder styles).
  final Finder scrollable =
      find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
  final ScrollableState state = tester.state<ScrollableState>(scrollable);
  final double extent = state.position.maxScrollExtent;

  for (double offset = 0; offset <= extent; offset += 160) {
    state.position.jumpTo(offset);
    await tester.pump();
    expect(
      tester.takeException(),
      isNull,
      reason:
          'settings down at $offset px, ${size.width.round()}x'
          '${size.height.round()} (text scale $scale)',
    );
  }
  for (double offset = extent; offset >= 0; offset -= 160) {
    state.position.jumpTo(offset);
    await tester.pump();
    expect(
      tester.takeException(),
      isNull,
      reason:
          'settings up at $offset px, ${size.width.round()}x'
          '${size.height.round()} (text scale $scale)',
    );
  }
}

Future<void> _onboardingConsent(
  WidgetTester tester,
  Size size,
  double scale,
) async {
  await _pumpSurface(
    tester,
    size: size,
    scale: scale,
    home: const OnboardingScreen(),
  );
  expect(find.text(enL10n.onboardingTitle), findsOneWidget);
  expect(find.text(enL10n.continueButton), findsOneWidget);
}

Future<void> _onboardingKeyStep(
  WidgetTester tester,
  Size size,
  double scale,
) async {
  await _pumpSurface(
    tester,
    size: size,
    scale: scale,
    home: const OnboardingScreen(),
  );

  await tester.ensureVisible(find.byType(Checkbox));
  await tester.tap(find.byType(Checkbox));
  await tester.pump();
  await tester.ensureVisible(find.text(enL10n.continueButton));
  await tester.tap(find.text(enL10n.continueButton));
  await tester.pump();
  await tester.pump();

  expect(find.text(enL10n.onboardingKeyTitle), findsOneWidget);
  expect(find.byType(TextField), findsOneWidget);
  expect(find.text(enL10n.onboardingLater), findsOneWidget);
}

Future<void> _recoveryGate(WidgetTester tester, Size size, double scale) async {
  await _pumpSurface(
    tester,
    size: size,
    scale: scale,
    home: const RecoveryCodeGate(child: Scaffold(body: Text('app-content'))),
    recoveryService:
        (SharedPreferences prefs) => RecoveryCodeService(
          cipher: ConversationCipher(_cipherKey()),
          preferences: prefs,
          keyWrap: KeyWrap(iterations: 7, offloadKdf: false),
        ),
  );
  expect(find.text(enL10n.recoveryCodeTitle), findsOneWidget);
  expect(find.text(enL10n.recoveryCodeSaved), findsOneWidget);
  expect(find.byType(SelectableText), findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('home empty state has no overflow on the small-screen matrix', (
    tester,
  ) async {
    await _runMatrix(tester, 'home empty', _homeEmpty);
  });

  testWidgets('home with a user message has no overflow', (tester) async {
    await _runMatrix(tester, 'home with a user message', _homeWithUserMessage);
  });

  testWidgets('home with the not-configured error has no overflow', (
    tester,
  ) async {
    await _runMatrix(tester, 'home not-configured error', _homeWithKeyError);
  });

  testWidgets('chats empty state has no overflow', (tester) async {
    await _runMatrix(tester, 'chats empty', _chatsEmpty);
  });

  testWidgets('chats list has no overflow', (tester) async {
    await _runMatrix(tester, 'chats with two rows', _chatsWithTwoRows);
  });

  testWidgets('settings has no overflow through two scroll passes', (
    tester,
  ) async {
    await _runMatrix(tester, 'settings', _settings);
  });

  testWidgets('onboarding consent step has no overflow', (tester) async {
    await _runMatrix(tester, 'onboarding consent', _onboardingConsent);
  });

  testWidgets('onboarding key step has no overflow', (tester) async {
    await _runMatrix(tester, 'onboarding key step', _onboardingKeyStep);
  });

  testWidgets('recovery gate has no overflow', (tester) async {
    await _runMatrix(tester, 'recovery gate', _recoveryGate);
  });

  testWidgets('dark smoke: the entry screens render at 360x640 x1.0', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pumpSurface(
      tester,
      size: const Size(360, 640),
      scale: 1,
      theme: darkModeTheme,
      home: const OnboardingScreen(),
    );
    expect(
      tester.takeException(),
      isNull,
      reason: 'onboarding consent overflows in the dark theme',
    );
    expect(find.text(enL10n.onboardingTitle), findsOneWidget);
    expect(
      Theme.of(tester.element(find.text(enL10n.onboardingTitle))).brightness,
      Brightness.dark,
      reason: 'the smoke pass must actually render the dark tokens',
    );

    await _pumpSurface(
      tester,
      size: const Size(360, 640),
      scale: 1,
      theme: darkModeTheme,
      home: const RecoveryCodeGate(child: Scaffold(body: Text('app-content'))),
      recoveryService:
          (SharedPreferences prefs) => RecoveryCodeService(
            cipher: ConversationCipher(_cipherKey()),
            preferences: prefs,
            keyWrap: KeyWrap(iterations: 7, offloadKdf: false),
          ),
    );
    expect(
      tester.takeException(),
      isNull,
      reason: 'the recovery gate overflows in the dark theme',
    );
    expect(find.text(enL10n.recoveryCodeTitle), findsOneWidget);
  });
}
