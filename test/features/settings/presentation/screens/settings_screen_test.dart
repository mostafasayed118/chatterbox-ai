import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/ai/data/river/river_engine.dart';
import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/max_tokens_provider.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/system_prompt_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/core/domain/ports/key_store.dart';
import 'package:chat_ai_app/core/data/keys/key_preferences.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/presentation/providers/key_store_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/core/presentation/theme/theme_notifier.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_data_tile.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_migration_tile.dart';
import 'package:chat_ai_app/features/notifications/data/prefs_reminder_store.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/notification_providers.dart';
import 'package:chat_ai_app/features/notifications/presentation/widgets/reminder_settings_tile.dart';
import 'package:chat_ai_app/features/recovery/presentation/widgets/recovery_code_tile.dart';
import 'package:chat_ai_app/features/settings/presentation/screens/settings_screen.dart';
import 'package:chat_ai_app/features/settings/presentation/providers/locale_provider.dart';
import 'package:chat_ai_app/features/settings/presentation/widgets/settings_sections.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// The platform store is already pinned by shared_preferences; importing it
// directly in a test is what lets us fail an individual platform write.
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../../../../helpers/fake_notification_platform.dart';
import '../../../../helpers/l10n.dart';

/// Preferences whose platform writes can be made to fail on demand.
class _ControllablePrefsStore extends InMemorySharedPreferencesStore {
  _ControllablePrefsStore(super.data) : super.withData();

  bool failWrites = false;
  bool failRemovals = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (failWrites) return false;
    return super.setValue(valueType, key, value);
  }

  @override
  Future<bool> remove(String key) async {
    if (failRemovals) return false;
    return super.remove(key);
  }
}

Future<(SharedPreferences, _ControllablePrefsStore)> _failingPrefs() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final _ControllablePrefsStore store = _ControllablePrefsStore(
    <String, Object>{},
  );
  SharedPreferencesStorePlatform.instance = store;
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  return (prefs, store);
}

/// A key store whose secure write succeeds but whose delete cannot be
/// confirmed.
class _StickyKeyStore extends MemoryKeyStore {
  @override
  Future<bool> delete() async => false;
}

/// A store whose encryption migration outcome can be controlled.
class _MigrationStore extends PrefsConversationStore {
  _MigrationStore(super.preferences);

  bool migrationResult = true;
  bool throwOnMigration = false;
  int migrationCalls = 0;

  @override
  Future<bool> migrateToEncrypted() async {
    migrationCalls++;
    if (throwOnMigration) throw StateError('storage unavailable');
    return migrationResult;
  }
}

void main() {
  late SharedPreferences prefs;
  late MemoryKeyStore keyStore;
  late FakeNotificationPlatform platform;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    keyStore = MemoryKeyStore();
    platform = FakeNotificationPlatform();
  });

  Future<ProviderContainer> pumpSettings(
    WidgetTester tester, {
    KeyStore? store,
    List<Widget>? extraTiles,
    SharedPreferences? preferences,
    ConversationStore? conversationStore,
    bool initialKeyFailure = false,
    bool initialMigrationFailure = false,
    double bottomInset = 0,
    Size size = const Size(1000, 2400),
    double textScaler = 1,
    ThemeData? theme,
    Locale? locale,
    List<Override> extraOverrides = const <Override>[],
  }) async {
    // A tall surface so the whole form, including the security note at the
    // bottom of the list, is laid out and built.
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(preferences ?? prefs),
        keyPreferencesProvider.overrideWithValue(
          KeyPreferences(preferences ?? prefs),
        ),
        conversationStoreProvider.overrideWithValue(
          conversationStore ?? PrefsConversationStore(preferences ?? prefs),
        ),
        keyStoreProvider.overrideWithValue(store ?? keyStore),
        notificationPlatformProvider.overrideWithValue(platform),
        reminderStoreProvider.overrideWith(
          (ref) => PrefsReminderStore(ref.watch(sharedPreferencesProvider)),
        ),
        if (initialKeyFailure)
          initialKeyStorageFailedProvider.overrideWithValue(true),
        if (initialMigrationFailure)
          initialConversationMigrationFailedProvider.overrideWithValue(true),
        ...extraOverrides,
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: theme ?? lightModeTheme,
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder:
                (BuildContext context) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(textScaler),
                    padding: MediaQuery.paddingOf(
                      context,
                    ).copyWith(bottom: bottomInset),
                    viewPadding: MediaQuery.viewPaddingOf(
                      context,
                    ).copyWith(bottom: bottomInset),
                  ),
                  child: SettingsScreen(
                    headerTiles: const <Widget>[ChatMigrationTile()],
                    extraTiles:
                        extraTiles ??
                        const <Widget>[ChatDataTile(), ReminderSettingsTile()],
                  ),
                ),
          ),
        ),
      ),
    );
    return container;
  }

  /// Lets the save snack bar time out so no timer is left pending.
  Future<void> drainSnackBar(WidgetTester tester) async {
    // The save handler is async, so the snack bar may only be shown on the
    // next turn; then finish its entrance before the auto-dismiss timer runs.
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  }

  /// Walks the whole settings list, failing on any layout exception.
  ///
  /// A [ListView] only builds what is on screen, so a probe that stops at the
  /// first frame would never lay out the rows near the bottom.
  Future<void> scrollThroughSettings(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    final Finder scrollable = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    final ScrollableState state = tester.state<ScrollableState>(
      scrollable.first,
    );
    final double extent = state.position.maxScrollExtent;
    for (double offset = 0; offset <= extent; offset += 200) {
      state.position.jumpTo(offset);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'overflow at $offset px');
    }
    state.position.jumpTo(extent);
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  /// The section rules currently built, top to bottom.
  List<Rect> ruleRects(WidgetTester tester) {
    final Finder rules = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Divider),
    );
    return <Rect>[
      for (var i = 0; i < rules.evaluate().length; i++)
        tester.getRect(rules.at(i)),
    ]..sort((Rect a, Rect b) => a.top.compareTo(b.top));
  }

  /// Walks the list down to the answer-length control.
  Future<void> revealAnswerLengthRow(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.byType(DropdownButton<int>),
      200,
      scrollable:
          find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
    );
    await tester.pumpAndSettle();
  }

  /// Asserts the selected theme segment is filled from the theme token in the
  /// theme currently under test.
  void expectSelectedSegmentFilled(WidgetTester tester) {
    final Finder segments = find.byType(SegmentedButton<ThemeMode>);
    final BuildContext context = tester.element(segments);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    expect(
      Theme.of(context).segmentedButtonTheme.style?.backgroundColor?.resolve(
        <WidgetState>{WidgetState.selected},
      ),
      scheme.secondaryContainer,
      reason: 'the theme must fill the selected segment',
    );

    final Material segmentFill = tester.widget<Material>(
      find
          .ancestor(
            of: find.descendant(
              of: segments,
              matching: find.text(enL10n.settingsThemeLight),
            ),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(
      segmentFill.color,
      scheme.secondaryContainer,
      reason: 'a selected segment must be visibly filled, not transparent',
    );
  }

  group('SettingsScreen', () {
    testWidgets('saving the key updates the provider and the key store', (
      tester,
    ) async {
      final ProviderContainer container = await pumpSettings(tester);

      await tester.enterText(find.byType(TextField).first, 'rv_secret');
      await tester.pump();
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pump();

      expect(container.read(apiKeyProvider), 'rv_secret');
      expect(keyStore.value, 'rv_secret');
      expect(
        prefs.getString('ai.api_key'),
        isNull,
        reason: 'the key must never be written to plaintext preferences',
      );
      expect(
        find.text(enL10n.settingsSaved),
        findsOneWidget,
        reason: 'a verified save reports success, not the button label',
      );

      await drainSnackBar(tester);
    });

    testWidgets('a write that cannot be read back is never called saved', (
      tester,
    ) async {
      await pumpSettings(tester, store: _UnverifiedKeyStore());

      await tester.enterText(find.byType(TextField).first, 'rv_secret');
      await tester.pump();
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pump();

      expect(find.text(enL10n.settingsKeyStorageFailed), findsOneWidget);
      expect(find.text(enL10n.settingsSaved), findsNothing);

      await drainSnackBar(tester);
    });

    testWidgets('a session-only store reports a session-only save', (
      tester,
    ) async {
      final _SessionOnlyKeyStore store = _SessionOnlyKeyStore();
      await pumpSettings(tester, store: store);

      await tester.enterText(find.byType(TextField).first, 'rv_secret');
      await tester.pump();
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pump();

      expect(store.value, 'rv_secret');
      expect(find.text(enL10n.settingsSavedForSession), findsOneWidget);
      expect(find.text(enL10n.settingsSaved), findsNothing);

      await drainSnackBar(tester);
    });

    testWidgets('a key that cannot be stored securely is reported', (
      tester,
    ) async {
      final _FailingKeyStore failing = _FailingKeyStore();
      final ProviderContainer container = await pumpSettings(
        tester,
        store: failing,
      );

      await tester.enterText(find.byType(TextField).first, 'rv_secret');
      await tester.pump();
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pump();

      expect(failing.value, 'rv_secret');
      expect(container.read(keyStorageFailedProvider), isTrue);
      expect(find.text(enL10n.settingsKeyStorageFailed), findsOneWidget);

      await drainSnackBar(tester);
    });

    testWidgets('the remove key button clears the stored key', (tester) async {
      final ProviderContainer container = await pumpSettings(tester);

      await tester.enterText(find.byType(TextField).first, 'rv_secret');
      await tester.pump();
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pump();
      expect(keyStore.value, 'rv_secret');
      await drainSnackBar(tester);

      await tester.tap(find.text(enL10n.settingsClearKey));
      await tester.pump();

      expect(keyStore.value, isNull);
      expect(container.read(apiKeyProvider), isEmpty);
      expect(
        find.text(enL10n.settingsSaved),
        findsOneWidget,
        reason: 'a verified removal is a successful save of the new state',
      );

      await drainSnackBar(tester);
    });

    testWidgets('an unconfirmed removal is reported and never called saved', (
      tester,
    ) async {
      final _StickyKeyStore sticky = _StickyKeyStore();
      final ProviderContainer container = await pumpSettings(
        tester,
        store: sticky,
      );

      await tester.enterText(find.byType(TextField).first, 'rv_secret');
      await tester.pump();
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pump();
      expect(sticky.value, 'rv_secret');
      await drainSnackBar(tester);

      await tester.tap(find.text(enL10n.settingsClearKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(container.read(keyStorageFailedProvider), isTrue);
      expect(find.text(enL10n.settingsKeyStorageFailed), findsOneWidget);
      expect(
        find.text(enL10n.settingsSaved),
        findsNothing,
        reason: 'the key may still be on the device',
      );

      await drainSnackBar(tester);
    });

    testWidgets('a failed base URL write shows persistence feedback', (
      tester,
    ) async {
      final (SharedPreferences failingPrefs, _ControllablePrefsStore store) =
          await _failingPrefs();
      store.failWrites = true;
      final ProviderContainer container = await pumpSettings(
        tester,
        preferences: failingPrefs,
      );

      await tester.enterText(
        find.byType(TextField).at(1),
        'https://api.river.ai/v2',
      );
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pump();

      expect(find.text(enL10n.persistenceFailed), findsOneWidget);
      expect(find.text(enL10n.settingsSaved), findsNothing);
      expect(container.read(baseUrlProvider), 'https://api.river.ai/v2');

      await drainSnackBar(tester);
    });

    testWidgets(
      'the theme segmented button covers every mode and persists it',
      (tester) async {
        final ProviderContainer container = await pumpSettings(tester);

        expect(container.read(themeProvider), ThemeMode.light);

        await tester.tap(find.text(enL10n.settingsThemeDark));
        await tester.pump();
        expect(container.read(themeProvider), ThemeMode.dark);
        expect(prefs.getString(ThemeNotifier.storageKey), 'dark');

        // "System" is also the language dropdown label, so scope the tap to the
        // theme segments.
        await tester.tap(
          find.descendant(
            of: find.byType(SegmentedButton<ThemeMode>),
            matching: find.text(enL10n.settingsThemeSystem),
          ),
        );
        await tester.pump();
        expect(container.read(themeProvider), ThemeMode.system);
        expect(prefs.getString(ThemeNotifier.storageKey), 'system');

        await tester.tap(find.text(enL10n.settingsThemeLight));
        await tester.pump();
        expect(container.read(themeProvider), ThemeMode.light);
        expect(prefs.getString(ThemeNotifier.storageKey), 'light');
      },
    );

    testWidgets('a failed theme write shows persistence feedback', (
      tester,
    ) async {
      final (SharedPreferences failingPrefs, _ControllablePrefsStore store) =
          await _failingPrefs();
      store.failWrites = true;
      final ProviderContainer container = await pumpSettings(
        tester,
        preferences: failingPrefs,
      );

      await tester.tap(find.text(enL10n.settingsThemeDark));
      await tester.pump();

      expect(find.text(enL10n.persistenceFailed), findsOneWidget);
      expect(container.read(themeProvider), ThemeMode.light);

      await drainSnackBar(tester);
    });

    testWidgets('a failed language write shows persistence feedback', (
      tester,
    ) async {
      final (SharedPreferences failingPrefs, _ControllablePrefsStore store) =
          await _failingPrefs();
      store.failWrites = true;
      final ProviderContainer container = await pumpSettings(
        tester,
        preferences: failingPrefs,
      );

      await tester.tap(find.byType(DropdownButton<Locale?>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(enL10n.languageArabic).last);
      await tester.pump();

      expect(find.text(enL10n.persistenceFailed), findsOneWidget);
      expect(container.read(localeProvider), isNull);

      await drainSnackBar(tester);
    });

    testWidgets('a boot key-storage failure is surfaced once', (tester) async {
      await pumpSettings(tester, initialKeyFailure: true);
      await tester.pump();

      expect(find.text(enL10n.settingsKeyStorageFailed), findsOneWidget);
      await drainSnackBar(tester);
      expect(find.text(enL10n.settingsKeyStorageFailed), findsNothing);

      // A rebuild must not replay the boot warning.
      await tester.tap(find.byIcon(Icons.visibility_off));
      await tester.pump();
      expect(find.text(enL10n.settingsKeyStorageFailed), findsNothing);
    });

    testWidgets('shows the security note', (tester) async {
      await pumpSettings(tester);

      expect(find.text(enL10n.settingsSecurityNote), findsOneWidget);
    });

    testWidgets('separates major sections with themed hairlines', (
      tester,
    ) async {
      await pumpSettings(tester);

      final Finder dividers = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Divider),
      );
      expect(dividers, findsWidgets);
      for (final Divider divider in tester.widgetList<Divider>(dividers)) {
        expect(
          divider.height,
          32,
          reason: 'one section rhythm, no one-off gaps',
        );
      }

      final BuildContext context = tester.element(dividers.first);
      final ThemeData theme = Theme.of(context);
      expect(
        DividerTheme.of(context).color,
        theme.colorScheme.outlineVariant,
        reason: 'the rule token is themed, not left to the M3 default',
      );

      // The painted check alone would still pass on Material's M3 fallback
      // (outlineVariant when DividerTheme.color is null), so the theme
      // assertion above is the one that fails when dividerTheme is dropped.
      final Container rule = tester.widget<Container>(
        find.descendant(of: dividers.first, matching: find.byType(Container)),
      );
      final Border painted =
          (rule.decoration! as BoxDecoration).border! as Border;
      expect(
        painted.bottom.color,
        theme.colorScheme.outlineVariant,
        reason: 'the rendered divider resolves the hairline token',
      );
      expect(painted.bottom.width, 1, reason: 'a hairline, not a rule');
    });

    testWidgets('pins the rule count in the default settings state', (
      tester,
    ) async {
      // Default harness: conversations are not encrypted, so no recovery tile.
      await pumpSettings(tester);

      // api key, base URL, prompt, model, answer length, theme, language,
      // chat data, reminder, security note: ten sections, nine rules.
      expect(ruleRects(tester), hasLength(9));
    });

    testWidgets('a hidden recovery tile leaves no empty band between rules', (
      tester,
    ) async {
      // The recovery tile hides itself (`SizedBox.shrink`) unless conversations
      // are encrypted, which is this harness's default.
      await pumpSettings(
        tester,
        extraTiles: const <Widget>[
          ReminderSettingsTile(),
          RecoveryCodeTile(),
          ChatDataTile(),
        ],
      );

      expect(find.text(enL10n.settingsRecovery), findsNothing);
      final Rect hidden = tester.getRect(find.byType(RecoveryCodeTile));
      expect(hidden.height, 0, reason: 'the tile must take no space at all');

      final List<Rect> rules = ruleRects(tester);
      // api key, base URL, prompt, model, answer length, theme, language,
      // reminder, chat data, security note.
      expect(rules, hasLength(9));

      for (var i = 1; i < rules.length; i++) {
        expect(
          rules[i].top - rules[i - 1].top,
          greaterThan(32),
          reason:
              'two rules may never touch: a zero-height tile between them is '
              'the empty band this test exists to prevent',
        );
      }

      // The precise shape of the regression: the hidden tile sat between the
      // rule for the tile above it and the rule before the security note.
      final bool ruleAbove = rules.any(
        (Rect rule) => (rule.bottom - hidden.top).abs() < 1,
      );
      final bool ruleBelow = rules.any(
        (Rect rule) => (rule.top - hidden.bottom).abs() < 1,
      );
      expect(
        ruleAbove && ruleBelow,
        isFalse,
        reason: 'the hidden recovery tile must not be sandwiched by two rules',
      );
    });

    testWidgets('keeps the header slot out of the section rhythm', (
      tester,
    ) async {
      await pumpSettings(tester, initialMigrationFailure: true);

      final Rect banner = tester.getRect(
        find.text(enL10n.settingsEncryptionMigrationFailed),
      );
      final Rect apiKey = tester.getRect(find.byType(SettingsApiKeySection));
      expect(banner.bottom, lessThanOrEqualTo(apiKey.top));

      final List<Rect> rules = ruleRects(tester);
      expect(rules.first.top, greaterThanOrEqualTo(apiKey.bottom));
    });

    testWidgets('both pickers are underline-free dropdowns', (tester) async {
      await pumpSettings(tester);

      expect(find.byType(DropdownButtonHideUnderline), findsNWidgets(2));
      expect(find.byType(DropdownButton<int>), findsOneWidget);
      expect(find.byType(DropdownButton<Locale?>), findsOneWidget);
      expect(find.byType(SegmentedButton<int>), findsNothing);
      expect(find.byIcon(Icons.expand_more), findsNWidgets(2));
    });

    testWidgets('the selected theme segment is filled in the light theme', (
      tester,
    ) async {
      await pumpSettings(tester);
      expectSelectedSegmentFilled(tester);
    });

    testWidgets('the selected theme segment is filled in the dark theme', (
      tester,
    ) async {
      await pumpSettings(tester, theme: darkModeTheme);
      expectSelectedSegmentFilled(tester);
    });

    testWidgets('the destructive actions are painted with the error ink', (
      tester,
    ) async {
      await prefs.setString(SystemPromptNotifier.storageKey, 'Be concise.');
      await pumpSettings(tester);
      await tester.enterText(find.byType(TextField).first, 'rv_secret');
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pumpAndSettle();

      final ColorScheme scheme =
          Theme.of(tester.element(find.byType(SettingsScreen))).colorScheme;
      Color? ink(String label) => tester
          .widget<TextButton>(find.widgetWithText(TextButton, label))
          .style
          ?.foregroundColor
          ?.resolve(<WidgetState>{});

      expect(ink(enL10n.settingsClearKey), scheme.error);
      expect(ink(enL10n.settingsSystemPromptClear), scheme.error);
      expect(ink(enL10n.settingsClearAllChats), scheme.error);

      await drainSnackBar(tester);
    });

    testWidgets('a disabled destructive action keeps the muted ink', (
      tester,
    ) async {
      await pumpSettings(tester);

      final TextButton removeKey = tester.widget<TextButton>(
        find.widgetWithText(TextButton, enL10n.settingsClearKey),
      );
      expect(removeKey.onPressed, isNull);
      expect(
        removeKey.style,
        isNull,
        reason: 'a disabled action must not be painted error red',
      );

      final TextButton clearPrompt = tester.widget<TextButton>(
        find.widgetWithText(TextButton, enL10n.settingsSystemPromptClear),
      );
      expect(clearPrompt.onPressed, isNull);
      expect(clearPrompt.style, isNull);
    });

    testWidgets('lays out at 360x640 without overflow', (tester) async {
      await pumpSettings(
        tester,
        size: const Size(360, 640),
        extraTiles: const <Widget>[
          ReminderSettingsTile(),
          RecoveryCodeTile(),
          ChatDataTile(),
        ],
      );

      await scrollThroughSettings(tester);
    });

    testWidgets('lays out at 320x640 without overflow', (tester) async {
      await pumpSettings(
        tester,
        size: const Size(320, 640),
        extraTiles: const <Widget>[
          ReminderSettingsTile(),
          RecoveryCodeTile(),
          ChatDataTile(),
        ],
      );

      await scrollThroughSettings(tester);
    });

    testWidgets('lays out at 360x640 and textScaler 2.0 without overflow', (
      tester,
    ) async {
      await pumpSettings(
        tester,
        size: const Size(360, 640),
        textScaler: 2,
        extraTiles: const <Widget>[
          ReminderSettingsTile(),
          RecoveryCodeTile(),
          ChatDataTile(),
        ],
      );

      await scrollThroughSettings(tester);
    });

    testWidgets(
      'the settings list keeps its last row above the system nav bar',
      (tester) async {
        await pumpSettings(tester, bottomInset: 48);

        final ListView list = tester.widget<ListView>(
          find.ancestor(
            of: find.text(enL10n.settingsSecurityNote),
            matching: find.byType(ListView),
          ),
        );

        expect(list.padding, const EdgeInsets.fromLTRB(16, 16, 16, 64));
      },
    );

    testWidgets('hides the migration banner when encryption completed', (
      tester,
    ) async {
      await pumpSettings(tester);

      expect(find.text(enL10n.settingsEncryptionMigrationFailed), findsNothing);
      expect(find.text(enL10n.retry), findsNothing);
    });

    testWidgets('shows the migration banner when encryption is incomplete', (
      tester,
    ) async {
      await pumpSettings(tester, initialMigrationFailure: true);

      expect(
        find.text(enL10n.settingsEncryptionMigrationFailed),
        findsOneWidget,
      );
      expect(find.text(enL10n.retry), findsOneWidget);
    });

    testWidgets('a successful migration retry clears the banner', (
      tester,
    ) async {
      final SharedPreferences migrationPrefs = prefs;
      final _MigrationStore store = _MigrationStore(migrationPrefs);
      final ProviderContainer container = await pumpSettings(
        tester,
        conversationStore: store,
        initialMigrationFailure: true,
      );

      await tester.tap(find.text(enL10n.retry));
      await tester.pump();
      await tester.pump();

      expect(store.migrationCalls, 1);
      expect(container.read(conversationMigrationFailedProvider), isFalse);
      expect(find.text(enL10n.settingsEncryptionMigrationFailed), findsNothing);
    });

    testWidgets('a failed migration retry keeps the banner and reports it', (
      tester,
    ) async {
      final _MigrationStore store = _MigrationStore(prefs)
        ..migrationResult = false;
      final ProviderContainer container = await pumpSettings(
        tester,
        conversationStore: store,
        initialMigrationFailure: true,
      );

      await tester.tap(find.text(enL10n.retry));
      await tester.pump();
      await tester.pump();

      expect(store.migrationCalls, 1);
      expect(container.read(conversationMigrationFailedProvider), isTrue);
      expect(
        find.text(enL10n.settingsEncryptionMigrationFailed),
        findsOneWidget,
      );
      expect(find.text(enL10n.persistenceFailed), findsOneWidget);

      await drainSnackBar(tester);
    });

    testWidgets('a throwing migration retry keeps the banner and reports it', (
      tester,
    ) async {
      final _MigrationStore store = _MigrationStore(prefs)
        ..throwOnMigration = true;
      final ProviderContainer container = await pumpSettings(
        tester,
        conversationStore: store,
        initialMigrationFailure: true,
      );

      await tester.tap(find.text(enL10n.retry));
      await tester.pump();
      await tester.pump();

      expect(store.migrationCalls, 1);
      expect(container.read(conversationMigrationFailedProvider), isTrue);
      expect(
        find.text(enL10n.settingsEncryptionMigrationFailed),
        findsOneWidget,
      );
      expect(find.text(enL10n.persistenceFailed), findsOneWidget);

      await drainSnackBar(tester);
    });

    testWidgets('renders only the injected feature tiles', (tester) async {
      await pumpSettings(
        tester,
        extraTiles: const <Widget>[Text('custom-tile')],
      );

      expect(find.text('custom-tile'), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.text(enL10n.settingsClearAllChats), findsNothing);
    });

    testWidgets('the chat clear action only clears after confirmation', (
      tester,
    ) async {
      await PrefsConversationStore(prefs).saveAll(<Conversation>[
        const Conversation(
          id: 'c1',
          messages: <Message>[
            Message(text: 'saved message', role: MessageRole.user),
          ],
          updatedAtMs: 1,
        ),
      ]);
      await PrefsConversationStore(prefs).saveActiveId('c1');
      // A legacy whole-history blob would survive a clear that only used the
      // single-chat copy or skipped the store's clear().
      await prefs.setString(
        ConversationStore.conversationsKey,
        Conversation.encodeAll(<Conversation>[
          const Conversation(
            id: 'legacy',
            messages: <Message>[],
            updatedAtMs: 1,
          ),
        ]),
      );

      final ProviderContainer container = await pumpSettings(tester);
      expect(container.read(chatProvider).messages, hasLength(1));

      await tester.ensureVisible(find.byType(ChatDataTile));
      await tester.pumpAndSettle();
      await tester.tap(find.text(enL10n.settingsClearAllChats));
      await tester.pumpAndSettle();

      expect(find.text(enL10n.deleteAllChatsConfirmTitle), findsOneWidget);
      expect(find.text(enL10n.deleteAllChatsConfirmBody), findsOneWidget);
      await tester.tap(find.text(enL10n.cancel));
      await tester.pumpAndSettle();

      expect(
        container.read(chatProvider).messages,
        hasLength(1),
        reason: 'cancelling must not clear the transcript',
      );

      await tester.tap(find.text(enL10n.settingsClearAllChats));
      await tester.pumpAndSettle();
      await tester.tap(find.text(enL10n.deleteAllChatsConfirm));
      await tester.pumpAndSettle();

      expect(container.read(chatProvider).messages, isEmpty);
      expect(
        container.read(chatProvider).conversations,
        hasLength(1),
        reason: 'clearing starts over with one fresh thread',
      );
      expect(
        prefs.getString(ConversationStore.conversationsKey),
        isNull,
        reason: 'the legacy blob must be removed by delete-all',
      );
    });

    testWidgets('an invalid base URL shows an inline error and is not saved', (
      tester,
    ) async {
      final ProviderContainer container = await pumpSettings(tester);

      await tester.enterText(
        find.byType(TextField).at(1),
        'http://api.river.ai/v1',
      );
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pump();

      expect(find.text(enL10n.baseUrlErrorInsecure), findsOneWidget);
      expect(container.read(baseUrlProvider), ApiConfig.environmentBaseUrl);
      expect(prefs.getString(BaseUrlNotifier.storageKey), isNull);

      await drainSnackBar(tester);
    });

    testWidgets('changing the host asks for confirmation first', (
      tester,
    ) async {
      final ProviderContainer container = await pumpSettings(tester);

      await tester.enterText(
        find.byType(TextField).at(1),
        'https://evil.example/v1',
      );
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pumpAndSettle();

      expect(find.text(enL10n.settingsBaseUrlHostChangedTitle), findsOneWidget);
      expect(
        find.text(enL10n.settingsBaseUrlHostChangedBody('evil.example')),
        findsOneWidget,
      );

      await tester.tap(find.text(enL10n.cancel));
      await tester.pumpAndSettle();

      expect(find.text(enL10n.settingsBaseUrlHostChangedTitle), findsNothing);
      expect(container.read(baseUrlProvider), ApiConfig.environmentBaseUrl);
      expect(prefs.getString(BaseUrlNotifier.storageKey), isNull);
      expect(keyStore.value, isNull);
    });

    testWidgets('cancelling the origin confirmation saves nothing', (
      tester,
    ) async {
      final ProviderContainer container = await pumpSettings(tester);

      await tester.enterText(find.byType(TextField).first, 'rv_secret');
      await tester.enterText(
        find.byType(TextField).at(1),
        'https://evil.example/v1',
      );
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pumpAndSettle();

      await tester.tap(find.text(enL10n.cancel));
      await tester.pumpAndSettle();

      expect(keyStore.value, isNull);
      expect(container.read(apiKeyProvider), isEmpty);
      expect(container.read(baseUrlProvider), ApiConfig.environmentBaseUrl);
      expect(prefs.getString(BaseUrlNotifier.storageKey), isNull);
    });

    testWidgets('confirming the host change saves the new base URL', (
      tester,
    ) async {
      final ProviderContainer container = await pumpSettings(tester);

      await tester.enterText(
        find.byType(TextField).at(1),
        'https://proxy.example/v1/',
      );
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pumpAndSettle();

      await tester.tap(find.text(enL10n.settingsBaseUrlHostChangedConfirm));
      await tester.pumpAndSettle();

      expect(container.read(baseUrlProvider), 'https://proxy.example/v1');
      expect(
        prefs.getString(BaseUrlNotifier.storageKey),
        'https://proxy.example/v1',
      );

      await drainSnackBar(tester);
    });

    testWidgets('changing only the port asks for confirmation', (tester) async {
      final ProviderContainer container = await pumpSettings(tester);

      await tester.enterText(
        find.byType(TextField).at(1),
        'https://api.river.ai:8443/v1',
      );
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pumpAndSettle();

      expect(
        find.text(enL10n.settingsBaseUrlHostChangedBody('api.river.ai:8443')),
        findsOneWidget,
      );

      await tester.tap(find.text(enL10n.settingsBaseUrlHostChangedConfirm));
      await tester.pumpAndSettle();

      expect(container.read(baseUrlProvider), 'https://api.river.ai:8443/v1');

      await drainSnackBar(tester);
    });

    testWidgets('saving custom instructions persists the trimmed prompt', (
      tester,
    ) async {
      final ProviderContainer container = await pumpSettings(tester);

      await tester.enterText(find.byType(TextField).at(2), '  Be concise.  ');
      await tester.pump();
      await tester.tap(find.text(enL10n.settingsSystemPromptSave));
      await tester.pump();

      expect(container.read(systemPromptProvider), 'Be concise.');
      expect(prefs.getString(SystemPromptNotifier.storageKey), 'Be concise.');
      expect(find.text(enL10n.settingsSystemPromptSaved), findsOneWidget);

      await drainSnackBar(tester);
    });

    testWidgets('clearing custom instructions removes the stored prompt', (
      tester,
    ) async {
      await prefs.setString(SystemPromptNotifier.storageKey, 'Be concise.');
      final ProviderContainer container = await pumpSettings(tester);

      expect(find.text('Be concise.'), findsOneWidget);

      await tester.tap(find.text(enL10n.settingsSystemPromptClear));
      await tester.pump();

      expect(container.read(systemPromptProvider), isEmpty);
      expect(prefs.getString(SystemPromptNotifier.storageKey), isNull);
      expect(find.text(enL10n.settingsSystemPromptCleared), findsOneWidget);

      await drainSnackBar(tester);
    });

    testWidgets('the prompt field is multiline and capped at the limit', (
      tester,
    ) async {
      await pumpSettings(tester);

      final TextField field = tester.widget<TextField>(
        find.byType(TextField).at(2),
      );
      expect(field.maxLength, SystemPromptNotifier.maxChars);
      expect(field.keyboardType, TextInputType.multiline);

      await tester.enterText(
        find.byType(TextField).at(2),
        'x' * (SystemPromptNotifier.maxChars + 50),
      );
      await tester.pump();

      expect(field.controller!.text.length, SystemPromptNotifier.maxChars);
    });

    testWidgets('the answer length control is hidden on the gateway path', (
      WidgetTester tester,
    ) async {
      await pumpSettings(
        tester,
        extraOverrides: <Override>[
          aiGatewayProvider.overrideWith((ref) {
            final engine = RiverEngine(
              config: const ApiConfig(
                baseUrl: 'https://api.test/v1',
                apiKey: 'k',
              ),
            );
            ref.onDispose(engine.dispose);
            return engine;
          }),
        ],
      );

      expect(find.text(enL10n.settingsMaxTokens), findsNothing);
      expect(
        find.text(enL10n.settingsMaxTokensHelp),
        findsNothing,
        reason:
            'the old 512–4096 dropdown must not appear when it has no effect',
      );
    });

    testWidgets('the answer length control reflects the stored budget', (
      tester,
    ) async {
      await prefs.setInt(MaxTokensNotifier.storageKey, 2048);
      await pumpSettings(tester);

      final DropdownButton<int> control = tester.widget<DropdownButton<int>>(
        find.byType(DropdownButton<int>),
      );

      expect(control.value, 2048);
      expect(
        control.items?.map((DropdownMenuItem<int> item) => item.value).toList(),
        MaxTokensNotifier.allowedValues,
      );
    });

    testWidgets('the answer length control defaults to 1024 when unset', (
      tester,
    ) async {
      await pumpSettings(tester);

      final DropdownButton<int> control = tester.widget<DropdownButton<int>>(
        find.byType(DropdownButton<int>),
      );

      expect(control.value, 1024);
    });

    for (final Size size in const <Size>[Size(320, 640), Size(360, 640)]) {
      for (final Locale locale in const <Locale>[Locale('en'), Locale('ar')]) {
        testWidgets('keeps the answer length value on the title line at '
            '${size.width}dp (${locale.languageCode})', (tester) async {
          await pumpSettings(tester, size: size, locale: locale);
          await revealAnswerLengthRow(tester);
          expect(tester.takeException(), isNull);

          final AppLocalizations l10n =
              locale.languageCode == 'ar' ? arL10n : enL10n;
          final Finder title = find.text(l10n.settingsMaxTokens);
          expect(title, findsOneWidget);

          final Rect titleBox = tester.getRect(title);
          final Rect control = tester.getRect(find.byType(DropdownButton<int>));
          expect(
            (control.center.dy - titleBox.center.dy).abs(),
            lessThanOrEqualTo(4),
            reason:
                'the value belongs on the title line, not centred against '
                'the help paragraph',
          );
        });
      }
    }

    testWidgets('changing the answer length persists the new budget', (
      tester,
    ) async {
      final ProviderContainer container = await pumpSettings(tester);

      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('4096').last);
      await tester.pumpAndSettle();

      expect(container.read(maxTokensProvider), 4096);
      expect(prefs.getInt(MaxTokensNotifier.storageKey), 4096);
    });

    testWidgets('a failed answer length write reverts and reports it', (
      tester,
    ) async {
      final (SharedPreferences failingPrefs, _ControllablePrefsStore store) =
          await _failingPrefs();
      await failingPrefs.setInt(MaxTokensNotifier.storageKey, 1024);
      final ProviderContainer container = await pumpSettings(
        tester,
        preferences: failingPrefs,
      );
      store.failWrites = true;

      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2048').last);
      await tester.pumpAndSettle();

      expect(
        container.read(maxTokensProvider),
        1024,
        reason: 'the control must not keep a value the disk rejected',
      );
      final DropdownButton<int> control = tester.widget<DropdownButton<int>>(
        find.byType(DropdownButton<int>),
      );
      expect(control.value, 1024);
      expect(find.text(enL10n.persistenceFailed), findsOneWidget);

      await drainSnackBar(tester);
    });

    testWidgets('enabling the reminder schedules the localized copy', (
      tester,
    ) async {
      final AppLocalizationsEn en = AppLocalizationsEn();
      await pumpSettings(tester);

      await tester.ensureVisible(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(platform.scheduled.single.title, en.reminderNotificationTitle);
      expect(platform.scheduled.single.body, en.reminderNotificationBody);
      expect(platform.initialisedChannelName, en.reminderToggle);
    });
  });
}

/// A store that accepts the write but cannot read it back.
class _UnverifiedKeyStore extends MemoryKeyStore {
  @override
  Future<bool> write(String value) async => true;
}

/// A store whose values live only for this process (the web build).
class _SessionOnlyKeyStore extends MemoryKeyStore {
  @override
  bool get isSessionOnly => true;
}

class _FailingKeyStore implements KeyStore {
  String? value;

  @override
  bool get isSessionOnly => false;

  @override
  Future<String?> read() async => value;

  @override
  Future<KeyReadResult> readWithStatus() async {
    final String? current = value;
    return current == null
        ? const KeyReadResult.missing()
        : KeyReadResult.present(current);
  }

  @override
  Future<bool> write(String value) async {
    this.value = value;
    return false;
  }

  @override
  Future<bool> delete() async {
    value = null;
    return true;
  }
}
