import 'package:chat_ai_app/core/presentation/clipboard/clipboard_service.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/core/ui/feedback.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_highlight/flutter_highlight.dart';
import 'package:flutter_highlight/themes/atom-one-dark.dart';
import 'package:flutter_highlight/themes/atom-one-light.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:highlight/languages/all.dart' show allLanguages;
import 'package:markdown/markdown.dart' as md;

/// Renders a fenced code block forced to LTR, with highlighting and a copy
/// action.
///
/// Without the LTR wrapper, an Arabic (RTL) layout flips the direction of the
/// code, which reorders operators and punctuation and makes the snippet
/// unreadable.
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
    // The fenced language class sits on the inner <code> element.
    String? className = element.attributes['class'];
    for (final md.Node child in element.children ?? const <md.Node>[]) {
      if (child is md.Element && child.tag == 'code') {
        className = child.attributes['class'] ?? className;
        break;
      }
    }
    return CodeBlockCard(
      code: code,
      language: codeLanguage(className),
      foreground: foreground,
    );
  }
}

/// Maps a markdown `language-*` class onto a registered highlight language.
String codeLanguage(String? className) {
  final raw = (className ?? '').trim().toLowerCase();
  if (raw.isEmpty) return 'plaintext';
  final String stripped = raw.startsWith('language-') ? raw.substring(9) : raw;
  const aliases = <String, String>{
    'js': 'javascript',
    'ts': 'typescript',
    'sh': 'bash',
    'shell': 'bash',
    'yml': 'yaml',
    'py': 'python',
    'rb': 'ruby',
    'cs': 'csharp',
    'c++': 'cpp',
    'objc': 'objectivec',
    'objective-c': 'objectivec',
    'html': 'xml',
    'vue': 'xml',
    'svg': 'xml',
    'text': 'plaintext',
  };
  final lang = aliases[stripped] ?? stripped;
  return allLanguages.containsKey(lang) ? lang : 'plaintext';
}

final Map<Brightness, Map<String, TextStyle>> _highlightThemes =
    <Brightness, Map<String, TextStyle>>{};

Map<String, TextStyle> _themeFor(Brightness brightness) {
  return _highlightThemes.putIfAbsent(brightness, () {
    final base =
        brightness == Brightness.dark ? atomOneDarkTheme : atomOneLightTheme;
    final root = base['root']!;
    return <String, TextStyle>{
      ...base,
      'root': root.copyWith(backgroundColor: Colors.transparent),
    };
  });
}

/// A code block with its language label and copy button.
class CodeBlockCard extends ConsumerWidget {
  const CodeBlockCard({
    super.key,
    required this.code,
    required this.language,
    required this.foreground,
  });

  final String code;
  final String language;
  final Color foreground;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 10, end: 2),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    language.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: FontSize.micro,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                      color: foreground.withValues(alpha: 0.6),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.copyCode,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: () async {
                    final bool copied;
                    try {
                      copied = await ref
                          .read(clipboardServiceProvider)
                          .setText(code);
                    } on Object {
                      return;
                    }
                    if (!copied || !context.mounted) return;
                    showToast(context, l10n.copiedToClipboard);
                  },
                  icon: Icon(
                    Icons.copy_rounded,
                    size: 16,
                    color: foreground.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
          Directionality(
            textDirection: TextDirection.ltr,
            child: HighlightView(
              code,
              language: language,
              theme: _themeFor(Theme.of(context).brightness),
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              textStyle: const TextStyle(
                fontSize: FontSize.extraSmall,
                height: 1.45,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
