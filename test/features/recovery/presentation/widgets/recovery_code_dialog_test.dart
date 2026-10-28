import 'dart:async';

import 'package:chat_ai_app/features/recovery/presentation/widgets/recovery_code_dialog.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/l10n.dart';

void main() {
  testWidgets('disables the field and both actions while a code is checked', (
    tester,
  ) async {
    final Completer<bool> verification = Completer<bool>();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: RecoveryCodeDialog(onSubmit: (_) => verification.future),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'ABCD-EFGH-JKMN');
    await tester.tap(find.text(enL10n.settingsSave));
    await tester.pump();

    expect(
      verification.isCompleted,
      isFalse,
      reason: 'the fake verification must still be in flight',
    );
    expect(find.text(enL10n.recoveryCodeInvalid), findsNothing);

    final TextField field = tester.widget<TextField>(find.byType(TextField));
    expect(
      field.enabled,
      isFalse,
      reason: 'a second submission must not race the running KDF',
    );
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, enL10n.cancel))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, enL10n.settingsSave),
          )
          .onPressed,
      isNull,
    );

    verification.complete(false);
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(find.byType(TextField)).enabled,
      isTrue,
      reason: 'a rejected code must let the user try again',
    );
    expect(find.text(enL10n.recoveryCodeInvalid), findsOneWidget);
  });
}
