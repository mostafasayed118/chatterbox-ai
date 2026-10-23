import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
// `markdown` is a transitive dependency of flutter_markdown_plus; the element
// type it exposes is required to implement a builder.
// ignore: depend_on_referenced_packages
import 'package:markdown/markdown.dart' as md;

/// Renders a fenced code block forced to LTR.
///
/// Without this, an Arabic (RTL) layout flips the direction of the code, which
/// reorders operators and punctuation and makes the snippet unreadable.
class LtrCodeBlockBuilder extends MarkdownElementBuilder {
  LtrCodeBlockBuilder({required this.foreground});

  /// Colour the block's text is drawn in.
  final Color foreground;

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final code = element.textContent.trimRight();
    if (code.isEmpty) return null;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SelectableText(
          code,
          textAlign: TextAlign.left,
          style: TextStyle(
            fontSize: 13,
            height: 1.45,
            fontFamily: 'monospace',
            color: foreground,
          ),
        ),
      ),
    );
  }
}
