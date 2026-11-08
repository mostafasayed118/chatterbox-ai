import 'package:flutter/widgets.dart';

/// Matches a single Unicode letter of any script.
final RegExp _letter = RegExp(r'^\p{L}$', unicode: true);

/// Hebrew, Arabic, Syriac, Thaana, NKo, Samaritan, Mandaic and their
/// presentation forms.
bool _isRtlLetter(int rune) =>
    (rune >= 0x0590 && rune <= 0x08FF) ||
    (rune >= 0xFB1D && rune <= 0xFDFF) ||
    (rune >= 0xFE70 && rune <= 0xFEFF) ||
    (rune >= 0x1EE00 && rune <= 0x1EEFF);

/// The direction a message body should be laid out in.
///
/// Chat content does not always match the UI language: an Arabic screen often
/// carries English questions and English answers. Laying an English sentence
/// out RTL moves its closing punctuation to the front (".like this"), so the
/// first letter of the text wins. Text with no letters (numbers, emoji,
/// punctuation only) keeps [fallback].
TextDirection messageTextDirection(String text, TextDirection fallback) {
  for (final int rune in text.runes) {
    if (!_letter.hasMatch(String.fromCharCode(rune))) continue;
    return _isRtlLetter(rune) ? TextDirection.rtl : TextDirection.ltr;
  }
  return fallback;
}
