import 'package:chat_ai_app/features/chat/presentation/widgets/prompt_insert.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('inserts at the caret', () {
    final controller = TextEditingController(text: 'hello world')
      ..selection = const TextSelection.collapsed(offset: 5);

    insertPrompt(controller, ', there');

    expect(controller.text, 'hello, there world');
    expect(controller.selection.baseOffset, 12);
  });

  test('replaces the selected range', () {
    final controller = TextEditingController(text: 'hello world')
      ..selection = const TextSelection(baseOffset: 6, extentOffset: 11);

    insertPrompt(controller, 'flutter');

    expect(controller.text, 'hello flutter');
    expect(controller.selection.baseOffset, 13);
  });

  test('appends when the field was never focused', () {
    final controller = TextEditingController(text: 'hello');

    insertPrompt(controller, ' world');

    expect(controller.text, 'hello world');
  });
}
