# UI/UX polish — implementation plan (2026-10-29)

**Spec:** `docs/architecture/2026-10-29-ui-ux-audit.md` (findings 1–25, severity-ranked).
This plan is its argument; where the two disagree, the audit wins and the task
records a ruling.

**Scope:** the visual and interaction defects the audit found. No new
dependencies, no new assets, no persistence changes. Exactly four intentional
behaviour changes, all in Task 2 and Task 5:

1. The app-bar theme toggle is removed (theme stays in Settings).
2. A "New chat" action replaces it on the chat app bar.
3. A `notConfigured`/`unauthorized` error bubble gains an "Open settings" action.
4. `Clear conversation` in the composer is only error-coloured when enabled.

**Out of scope (documented debt):** transcript timestamps (needs a data-model
change), Settings dirty-state guards, new illustration assets.

## Global constraints

- **Baseline suite:** 949 passed at `e1ea15d`. New tests are authorized; the
  count may only grow. A *drop* is a stop condition (a lost test).
- **Gates, every task:** `flutter analyze --no-pub` → 0 issues; full
  `flutter test --no-pub` → green; `dart format --output=none --set-exit-if-changed lib test`
  → 0 changed; `flutter test test/architecture` → green (R1–R9; new files must
  respect the layer rules).
- **Widths:** every changed layout must survive **320dp and 360dp** widths at
  `textScaler` 1.0, and must not throw at `textScaler 2.0` (scrolling is allowed;
  RenderFlex overflow is not).
- **Both themes** (light + dark) and **both locales** (en + ar, RTL). No
  `letterSpacing` on Arabic text.
- **Tokens only:** no raw `Color(0x…)` in widgets; `AppColors` is the token file.
  Semantic names, not colour names, in `ColorScheme`/`ThemeExtension` roles.
- **Accessibility preserved:** every icon button keeps a tooltip/label; 48×48
  minimum targets; no text baked into an image.
- **Behaviour neutrality everywhere else:** no assertion weakened, no test
  deleted. Tests updated only where the intentional changes above alter the UI.
- **One commit per task, no push.**
- `lib/l10n/app_ar.arb`/`app_en.arb` are edited **only in Task 5**; run
  `flutter gen-l10n` after editing and commit the generated files with it.

## Design tokens (authoritative for Task 1; later tasks consume them)

Radii: `radiusSm = 12` (code blocks), `radiusMd = 14` (inputs, dropdowns),
`radiusCard = 16` (cards, dialogs), `radiusBubble = 20` (message bubbles),
`radiusPill = 30` (primary buttons, composer).

Light scheme: `primary #3369FF`, `onPrimary #FFFFFF`, `primaryContainer #E3EAFE`,
`onPrimaryContainer #0B2E7A`, `secondary #5F6368`, `onSecondary #FFFFFF`,
`secondaryContainer #E9EDF7`, `onSecondaryContainer #1A1F2B`, `error #B3261E`,
`onError #FFFFFF`, `errorContainer #FDECEA`, `onErrorContainer #7A1212`,
`surface #FFFFFF`, `onSurface #111318`, `onSurfaceVariant #5F6368`,
`surfaceContainerHighest #F4F4F4`, `outline #858A93`, `outlineVariant #E3E5EA`,
`primaryText #2A57D8` (text ink on cards; `primary` stays the brand fill).

Dark scheme: `primary #8FA9FF`, `onPrimary #0A1B4D`, `primaryContainer #1E2A4D`,
`onPrimaryContainer #D6E0FF`, `secondary #B0B0B0`, `onSecondary #1A1D21`,
`secondaryContainer #262B33`, `onSecondaryContainer #E3E5EA`,
`error #F2B8B5`, `onError #601410`, `errorContainer #3A1D1D`,
`onErrorContainer #F9DEDC`, `surface #000000`, `onSurface #FFFFFF`,
`onSurfaceVariant #B0B0B0`, `surfaceContainerHighest #1A1D21`,
`outline #7A808A`, `outlineVariant #2A2E34`.

Type scale (both themes): `headlineSmall 24/w700 h1.25`,
`titleLarge 20/w700 h1.3`, `titleMedium 16/w600 h1.35`,
`bodyLarge 16/w400 h1.55`, `bodyMedium 14/w400 h1.6`,
`bodySmall 13/w400 h1.55`, `labelLarge 16/w600 h1.2`,
`labelMedium 12/w500 h1.3`. `bodySmall`/`labelMedium` use
`onSurfaceVariant` in both themes. Every role sets `letterSpacing: 0`.

**Task 1 rulings (applied in `63047a0..50a9b35`; later tasks must not undo):**
`textButtonTheme` ink is `primaryText` in light and `primary` in dark; disabled
buttons resolve to `onSurface` at 38%; dialogs are `surface` (light) /
`surfaceContainerHighest` (dark) with a 1px `outlineVariant` side; `canvasColor`
is `surfaceContainerHighest`; `outline` is ≥3:1 against both `surface` and
`surfaceContainerHighest`.

---

## Task 1 — Theme foundation

**Goal:** the token layer the rest of the plan consumes. No screen edits.

Files: `lib/core/presentation/theme/app_colors.dart`,
`lib/core/presentation/theme/app_theme.dart`, new
`test/core/presentation/theme/app_theme_test.dart`.

1. `AppColors`: add the palette tokens above as named constants (e.g.
   `errorLight`, `errorDark`, `surfaceMutedLight`, `surfaceMutedDark`,
   `outlineLight`, `outlineDark`, `onSurfaceLight`, `onSurfaceDark`). Split
   `composerShadow` into `composerShadowLight (0x14000000)` and
   `composerShadowDark (0x40000000)`; update the two `ChatPalette` constructors
   to take the matching one. Keep every currently-used constant (tests and
   widgets reference some of them).
2. Build `ColorScheme` from the full light/dark sets above — do **not** leave any
   role to Material's defaults where the audit found damage (`secondary`,
   `secondaryContainer`, `onSecondaryContainer`, `error`, `errorContainer`,
   `onErrorContainer`, `onSurfaceVariant`, `surfaceContainerHighest`, `outline`,
   `outlineVariant`, `primaryContainer`, `onPrimaryContainer`).
3. Replace the three-style `TextTheme` with the eight-role scale above, with
   `height` and explicit colours per theme. Keep the `FontSize` class (widgets
   still reference it) but stop using it for the theme's body roles.
4. Component themes:
   - `appBarTheme`: `backgroundColor: scheme.surface`,
     `foregroundColor: scheme.onSurface`, `elevation: 0`,
     `scrolledUnderElevation: 0`, `surfaceTintColor: Colors.transparent`,
     `titleTextStyle: textTheme.titleLarge`, and a 1px bottom hairline via
     `shape: const Border(bottom: BorderSide(color: …))` using `outlineVariant`.
   - `cardTheme`: elevation 0, `surfaceContainerHighest`, radius 16, 1px
     `outlineVariant` side, `margin: EdgeInsets.zero`.
   - `listTileTheme`: `titleTextStyle: titleMedium`,
     `subtitleTextStyle: bodySmall`, `iconColor: onSurfaceVariant`,
     `contentPadding: EdgeInsets.zero` is **not** global (leave default) —
     screens that relied on `contentPadding: zero` keep it locally.
   - `dialogTheme`: `surface`, radius 16, `titleTextStyle: titleLarge`,
     `contentTextStyle: bodyMedium`.
   - `inputDecorationTheme`: filled with `surfaceContainerHighest`, radius 14,
     `enabledBorder` 1px `outline`, `focusedBorder` 1.5px `primary`,
     `errorBorder`/`focusedErrorBorder` 1px `error`, `hintStyle: bodyMedium`
     with `onSurfaceVariant`, `contentPadding: (16, 14)`.
   - `segmentedButtonTheme`: selected fill `secondaryContainer`, selected
     foreground `onSecondaryContainer`, side 1px `outline`, text `labelLarge`.
   - `elevatedButtonTheme`: `backgroundColor: primary`, `foregroundColor:
     onPrimary`, disabled uses `surfaceContainerHighest` +
     `onSurfaceVariant`, radius 30, `textStyle: labelLarge`,
     `minimumSize: Size.fromHeight(52)`.
   - `textButtonTheme`: `foregroundColor: primary`, `textStyle: labelLarge`.
   - `chipTheme`: `labelStyle: bodyMedium`, radius 12, side `outline`.
5. Tests (`app_theme_test.dart`) assert, for both themes:
   `bodyLarge.fontSize == 16`; `bodySmall.color != bodyLarge.color`;
   `listTileTheme.titleTextStyle.fontSize == 16`;
   `appBarTheme.surfaceTintColor == Colors.transparent`;
   `colorScheme.secondaryContainer != colorScheme.secondary`;
   `colorScheme.error == AppColors.errorLight` (light only);
   contrast ≥ 4.5 for `onSurfaceVariant` on `surface` and on
   `surfaceContainerHighest` (a small WCAG helper in the test file);
   `inputDecorationTheme` radius 14.

**Do not** edit any screen in this task. Existing screen tests may fail on
styles; if one does, report it instead of editing the screen.

---

## Task 2 — Home: app bar, composer, empty state

**Goal:** findings 7, 8, 10, 12, 13, and the status-chip style of 19.

Files: `lib/features/chat/presentation/widgets/home_app_bar.dart`,
`composer.dart`, `empty_state.dart`, `status_chip.dart`, and their tests.

1. **App bar actions** become `[new chat, conversations, settings]`:
   - Remove the dark-mode `IconButton` and the `themeProvider` /
     `theme_notifier` usage entirely from this file.
   - Add `IconButton(tooltip: l10n.newChat, icon: Icons.add_comment_outlined,
     onPressed: () => ref.read(chatProvider.notifier).newConversation())` as the
     first action.
   - Title: `titleLarge`, `maxLines: 1`, `overflow: TextOverflow.ellipsis`,
     `color: colorScheme.onSurface` (drop the primary colour and the copied
     `FontSize.large`).
2. **Composer:**
   - Keep the string (Task 5 shortens it) and set `hintMaxLines: 1` on the field
     so the hint can never wrap into a clipped second line.
   - Clear icon: `color: hasMessages ? colors.error : null` so the disabled state
     uses the disabled tint; keep the confirm dialog.
   - Shadow: use the new `ChatPalette.composerShadow` (softer) with
     `blurRadius: 12, spreadRadius: 0`.
   - Keep both icon actions and their 48×48 constraints.
3. **Empty state:** illustration height **120**, top-level padding 20, title
   `headlineSmall`, subtitle `bodyMedium` with `colorScheme.onSurfaceVariant`
   inside `ConstrainedBox(maxWidth: 320)`, then a 20px gap before the prompt
   `Wrap`. The three prompts must be visible at 360×640 without scrolling
   (add a test with `tester.view.physicalSize = Size(360, 640)` and
   `devicePixelRatio = 1`).
4. **Status chip:** text style `labelMedium`, colour stays from `ChatPalette`.

Tests: update `home_app_bar`/composer expectations; new assertions that
(a) the theme toggle is gone and the new-chat action is present,
(b) `newConversation` is invoked (pump with a container and assert the chat state
resets to empty),
(c) the clear icon's colour is the disabled tint when the thread is empty,
(d) the empty state's prompts are on screen at 360×640.

---

## Task 3 — Entry screens: onboarding and the recovery gate

**Goal:** findings 2, 9; the onboarding typography of 3.

Files: `lib/features/auth/presentation/screens/onboarding_screen.dart`,
`lib/features/recovery/presentation/screens/recovery_code_gate.dart`, tests.

1. **Onboarding**
   - Title uses `headlineSmall` (drop `FontSize.extraLarge` + primary colour;
     keep centre alignment), subtitle `bodyMedium` muted, illustration **180**,
     top gap 16.
   - `_ContinueButton`: delete `SizedBox(width: 290, height: 50)`; the button is
     full-width inside the page padding with `minimumSize: Size.fromHeight(52)`
     and a `Row(mainAxisSize: MainAxisSize.min, children: [Text, 8, Icon])`.
   - `_KeySetupCard`: delete the inner `SizedBox(height: 50)`; the CTA is
     full-width with the themed minimum height. Remove the field's `labelText`
     (the card title already names it) so the duplicate floating label and the
     "River AI …" ellipsis disappear; keep `hintText: 'rv_...'`, `errorText`,
     and the visibility toggle.
   - Nothing may have a fixed height containing text.
2. **Recovery gate**
   - Render the 52-character / 13-group code as **four whole groups per line**
     (4 lines: 4/4/4/1 — the generator's shape, pinned by
     `secret_wrap.dart`), monospace,
     `fontSize: 16`, `height: 1.6`, `letterSpacing: 2`, centred, groups joined by
     `-` and lines by `\n`. The code must be one selectable text so it can be
     copied by hand; wrap the visual text in a `Semantics(label: _code)` with
     `ExcludeSemantics` around the visible text so screen readers read the raw
     code.
   - Code box: radius 12, `surfaceContainerHighest`, padding 16.
   - Icon 40, vertical gaps 12 (title/body/box/actions), CTA
     `minimumSize: Size.fromHeight(52)`.
   - At 360×640 the "I saved it" button must be on screen without scrolling
     (test with the same view override).
   - Keep the existing `_saving` guard and the copy/skip behaviour untouched.

Tests: onboarding CTA is not clipped (assert no overflow at 360×640 and at 2.0);
the key field has no floating label; the recovery gate shows the code in two
4-group lines, exposes the raw code as its semantics label, and shows the primary
action at 360×640. Update existing finders that matched the old single-line code.

---

## Task 4 — Settings layout and controls

**Goal:** findings 1, 5, 14, 15, 17 (settings side), plus the destructive-action
emphasis.

Files: `lib/features/settings/presentation/screens/settings_screen.dart`,
`.../widgets/settings_sections.dart`,
`lib/features/recovery/presentation/widgets/recovery_code_tile.dart`,
`lib/features/chat/presentation/widgets/chat_data_tile.dart`,
`lib/app/app.dart`, tests.

1. **Section rhythm:** replace the `SizedBox(height: 16)` separators between
   major sections with `const Divider(height: 32)` (use `outlineVariant` via the
   divider theme or an explicit colour from the scheme). Keep 8/4px gaps inside a
   section.
2. **Answer-length control:** replace the 4-segment `SegmentedButton` with a
   compact row — title `settingsMaxTokens`, help `bodySmall`, and a trailing
   `DropdownButton<int>` (`DropdownButtonHideUnderline`, `Icons.expand_more`,
   values 512/1024/2048/4096, label `'$tokens'`). It must fit 320dp without
   wrapping.
3. **Language control:** same shape — `DropdownButtonHideUnderline` +
   `Icons.expand_more` instead of the underlined text-field look. Keep the
   System/English/Arabic items and the null value for System.
4. **Theme control:** keep `SegmentedButton<ThemeMode>` (three short labels);
   it now gets its fill from the theme. Verify the selected segment is visibly
   filled in both themes (test: selected container colour equals
   `secondaryContainer`).
5. **Recovery tile:** stop using `trailing:` for the action. Layout:
   `Row(icon 20, 12, Expanded(Text(title, titleMedium)))`, then
   `Text(configured ? configured : warning, bodySmall)`, then a start-aligned
   `TextButton` with the existing label. No fixed heights, no `ListTile`.
   The "configured" line uses `onSurfaceVariant`, not `primary` (ink, not a link).
6. **Conversation list selection:** in `conversation_parts.dart` stop letting
   `ListTile(selected: true)` paint the title `primary`. Use
   `selectedTileColor: colorScheme.secondaryContainer` and keep the title
   `onSurface`; the leading bubble icon may stay `primary`. This closes the
   last primary-as-text pair on a filled surface.
7. **Destructive emphasis:** `ChatDataTile` becomes a start-aligned
   `TextButton.icon` with `foregroundColor: colorScheme.error` (no outline).
   `Remove key` and `Clear prompt` use the error colour too. Reorder the extra
   tiles in `app.dart` to `[ReminderSettingsTile, RecoveryCodeTile,
   ChatDataTile]` so the destructive action is last.
8. Keep every existing behaviour (save flows, validation, snackbars) untouched.

Tests: settings screen at 360×640 and 2.0 has no overflow; the recovery tile's
action is fully on screen; changing the answer-length dropdown persists the
value; the destructive buttons are error-coloured; a selected conversation row
keeps an `onSurface` title with a `secondaryContainer` tile fill.

---

## Task 5 — Feedback, copy, and dialogs

**Goal:** findings 11, 17 (dialogs), 19, 22, and the hint copy from 8.

Files: `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb` (+ regenerated
`lib/l10n/generated/*`), `lib/features/chat/presentation/widgets/message_bubble.dart`,
`message_actions.dart`, `conversation_parts.dart`, `composer.dart`,
`chat_data_tile.dart`, `lib/app/shell/web_encryption_gate.dart` (dialog buttons
only), tests.

1. **Copy (en + ar):**
   - `messageHint`: "Message" / "رسالة".
   - `online` / `offline`: "Ready" / "Unavailable" and "جاهز" / "غير متاح".
   - `reminderDescription` (ar): "تذكير بسيط يفتحلك الشات مرة كل يوم."
   - `errorNetwork` (ar): "الطلب مش قادر يوصل للموديل. اتأكد من الاتصال وجرّب تاني."
   - `settingsApiKeyConfigured` (ar): "المفتاح متظبط".
   - `noConversations` (ar): "مفيش محادثات لسه".
   - `deleteAllChatsConfirmBody` (ar): "هيتم حذف كل المحادثات المحفوظة. مش هينفع ترجع تاني."
   - Remove the now-unused `toggleDarkMode` key from both ARBs (the app-bar
     toggle is gone; nothing reads it).
   - No `letterSpacing` added anywhere. Run `flutter gen-l10n`.
   - `StatusChip`: "Unavailable" is longer than "Offline" and overflows the
     46px row at 320dp × 2.0. Wrap the label in `Flexible` with a single line +
     ellipsis (the picker beside it is already `Expanded`), and add a test that
     the app bar has no exception at 320×640 with `TextScaler.linear(2)`.
2. **Error → Settings:** in `message_bubble.dart`, when
   `message.errorCode` is `ChatErrorCode.notConfigured` or
   `ChatErrorCode.unauthorized`, render an `OpenSettingsButton` beside the retry
   control (new widget in `message_actions.dart`): `TextButton.icon` with
   `Icons.settings_outlined` + `l10n.openSettings`, pushing
   `AppRoutes.settings` (import `core/routing/routes.dart` — allowed by R1–R9).
   Other error codes keep only Retry.
3. **Dialogs:** give the delete-conversation dialog a title
   (`deleteConversation`) and paint its confirm action with
   `colorScheme.error`. Same error colour for the confirm in
   clear-conversation, delete-all-chats, and reset-encrypted-history dialogs.
   The destructive button text stays as-is.
4. Do not change any other copy.

Tests: error bubble for `notConfigured` shows "Open settings" and tapping it
lands on Settings; a `network` error does not show it; the delete dialog has a
title and its confirm button uses the error colour; AR strings for the five
rewritten keys are pinned (extend the existing localization test if it pins
values).

---

## Task 6 — Scale guards and final sweep

**Goal:** close the coverage gap; prove 320/360 × 2.0 across every screen.

Files: new `test/ui/scale_overflow_test.dart` (path may be adjusted to fit the
existing test tree convention), plus any layout fixes the probes reveal.

1. Pump each surface in a `MediaQuery` with `textScaler: TextScaler.linear(2.0)`
   at `Size(320, 640)`, `Size(360, 640)`, and `Size(360, 780)`:
   Home empty, Home with a user message, Home with the not-configured error,
   Chats empty, Chats with two rows, Settings (scrolled through in two passes),
   Onboarding consent step, Onboarding key step, Recovery gate.
   Use the existing providers/harness helpers; stub what is needed and never hit
   the network. `tester.takeException()` must be null for every pump.
2. Fix every overflow, clipped label, or off-screen primary action the probes
   find. Keep the fixes inside the screens the plan already owns; if a probe
   exposes something outside those files, fix the smallest safe change and
   disclose it.
3. Record the final count and the exact three sizes in the report.
4. While these files are open, close the Task 5 minors:
   - extract `const double kModelPickerMaxWidth = 150;` in `model_picker.dart` and
     use it for both the picker and the status-chip cap in `home_app_bar.dart`;
   - pin `didExceedMaxLines == false` for the status label at scale 1.0 (the
     "Unavailable" label currently has 2px of headroom);
   - add `runSpacing: 4` to the error-action `Wrap`;
   - document on `StatusChip` that it requires a bounded width;
   - assert the app bar exposes the `newChat` / `conversationsTitle` /
     `settingsTitle` tooltips (the removed theme toggle is currently guarded only
     by forbidden icons).
5. Pump the onboarding consent step and the recovery gate once in the dark theme
   at 360×640 × 1.0 (a smoke pass; the probe above covers both themes' tokens
   only through code, not rendering).

---

## Task 7 — Docs truth pass

Files: `README.md` only (and `docs/architecture/2026-10-29-ui-ux-audit.md` if a
finding's fix differs from what it says).

1. Add a short "Design tokens" paragraph under the structure section: where the
   theme lives, the five radii, the type roles, and the rule that widgets read
   `Theme.of(context).textTheme` / `colorScheme` instead of literal sizes or
   colours.
2. Put the two verification widths and the 2.0 requirement into the Gates list.
3. Do not touch `CHANGELOG.md` or the architecture spec from the previous
   campaign.
