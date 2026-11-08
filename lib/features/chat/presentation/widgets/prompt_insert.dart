import 'package:flutter/widgets.dart';

/// Inserts [prompt] into the composer at the caret, replacing a selection.
///
/// A field that was never focused reports an invalid selection; the prompt is
/// appended then, which is what a user expects from "insert this prompt".
void insertPrompt(TextEditingController controller, String prompt) {
  final String text = controller.text;
  final TextSelection selection = controller.selection;
  final int start = selection.isValid ? selection.start : text.length;
  final int end = selection.isValid ? selection.end : text.length;
  final String next = text.replaceRange(start, end, prompt);
  controller.value = TextEditingValue(
    text: next,
    selection: TextSelection.collapsed(offset: start + prompt.length),
  );
}
