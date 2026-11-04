import 'package:chat_ai_app/features/settings/presentation/screens/advanced_settings_screen.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

/// Opens the advanced AI controls from the Settings list.
class AdvancedSettingsTile extends StatelessWidget {
  const AdvancedSettingsTile({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // The tile owns the rule above it, matching the other settings tiles.
        const Divider(height: 32),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.advancedSettingsTitle),
          subtitle: Text(l10n.advancedSettingsSubtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (BuildContext _) => const AdvancedSettingsScreen(),
              ),
            );
          },
        ),
      ],
    );
  }
}
