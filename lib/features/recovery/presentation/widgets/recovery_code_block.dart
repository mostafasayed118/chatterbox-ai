import 'package:chat_ai_app/core/presentation/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Shows a recovery code as whole 4-character groups.
///
/// Each group is its own [Text] box, so a group can never break across a line
/// however narrow the surface or large the text scale: the [Wrap] only ever
/// moves a whole group to the next run. The code is transcribed by hand, so a
/// split group is a transcription error waiting to happen.
///
/// The visible groups are excluded from semantics; the raw [code] is exposed as
/// the block's label so assistive tech reads the canonical string, hyphens
/// included, instead of the wrapped layout.
class RecoveryCodeBlock extends StatelessWidget {
  const RecoveryCodeBlock({super.key, required this.code});

  /// The canonical, hyphen-grouped recovery code.
  final String code;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<String> groups = code.split('-');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Semantics(
        label: code,
        child: ExcludeSemantics(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: <Widget>[
              for (final String group in groups)
                Text(
                  group,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontFamily: 'monospace',
                    height: 1.6,
                    letterSpacing: 2,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
