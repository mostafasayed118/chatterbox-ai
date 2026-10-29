import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/conversation_parts.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const Conversation conversation = Conversation(
    id: 'c1',
    title: 'Alpha',
    messages: <Message>[],
    updatedAtMs: 1,
  );

  Future<void> pumpTile(WidgetTester tester, {required bool isActive}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightModeTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ConversationTile(
            conversation: conversation,
            isActive: isActive,
            dateLabel: 'Oct 29',
            onDelete: () {},
            onRename: () {},
            onExport: () {},
            onTap: () {},
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('a selected row is filled with secondaryContainer and keeps an '
      'onSurface title', (tester) async {
    await pumpTile(tester, isActive: true);

    final ColorScheme scheme = lightModeTheme.colorScheme;
    final ListTile tile = tester.widget<ListTile>(find.byType(ListTile));
    expect(tile.selected, isTrue);
    expect(tile.selectedTileColor, scheme.secondaryContainer);
    expect(tile.selectedColor, scheme.onSurface);

    final RenderParagraph title = tester.renderObject<RenderParagraph>(
      find.text('Alpha'),
    );
    expect(
      title.text.style?.color,
      scheme.onSurface,
      reason: 'a selected title is not a link',
    );

    final Text subtitle = tester.widget<Text>(find.text('Oct 29'));
    expect(
      subtitle.style?.color,
      scheme.onSurfaceVariant,
      reason: 'the date line keeps the muted role on a selected row',
    );
    final RenderParagraph subtitleParagraph = tester
        .renderObject<RenderParagraph>(find.text('Oct 29'));
    expect(
      subtitleParagraph.text.style?.color,
      scheme.onSurfaceVariant,
      reason: 'selectedColor must not repaint the date as body copy',
    );

    final Ink fill = tester.widget<Ink>(
      find
          .descendant(of: find.byType(ListTile), matching: find.byType(Ink))
          .first,
    );
    expect(
      (fill.decoration! as ShapeDecoration).color,
      scheme.secondaryContainer,
      reason: 'the row fill carries the selection',
    );
  });

  testWidgets('an unselected row keeps the plain surface', (tester) async {
    await pumpTile(tester, isActive: false);

    final ListTile tile = tester.widget<ListTile>(find.byType(ListTile));
    expect(tile.selected, isFalse);

    final Ink fill = tester.widget<Ink>(
      find
          .descendant(of: find.byType(ListTile), matching: find.byType(Ink))
          .first,
    );
    final Color? color = (fill.decoration! as ShapeDecoration).color;
    expect(color, isNot(lightModeTheme.colorScheme.secondaryContainer));
  });
}
