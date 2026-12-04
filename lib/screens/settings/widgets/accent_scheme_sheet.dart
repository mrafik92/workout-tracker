import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/ui/ui.dart';

/// A small preview of an [AccentScheme] in the current brightness: a tile
/// in the scheme's button colour with a dot of its data accent (when the
/// two differ, as in Blue and Mono).
class AccentSchemeSwatch extends StatelessWidget {
  const AccentSchemeSwatch({super.key, required this.scheme});

  final AccentScheme scheme;

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(Theme.of(context).brightness, scheme);
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.cta,
        borderRadius: BorderRadius.circular(AppRadius.tile),
      ),
      child: p.accent == p.cta
          ? null
          : Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: p.accent,
                shape: BoxShape.circle,
              ),
            ),
    );
  }
}

/// Hub → Appearance → Colour: one row per [AccentScheme] with its swatch,
/// name and a line on what it does; the current one is ticked. Resolves to
/// the tapped scheme, or null when dismissed.
Future<AccentScheme?> showAccentSchemeSheet(
  BuildContext context, {
  required AccentScheme current,
}) {
  return showAppSheet<AccentScheme>(
    context,
    builder: (context) => AppSheet(
      title: 'Colour',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final scheme in AccentScheme.values)
            Semantics(
              selected: scheme == current,
              child: ListRow(
                leading: AccentSchemeSwatch(scheme: scheme),
                title: scheme.label,
                subtitle: scheme.description,
                chevron: false,
                trailing: scheme == current
                    ? Icon(Icons.check_rounded, color: context.colors.accent)
                    : null,
                onTap: () => Navigator.of(context).pop(scheme),
              ),
            ),
        ],
      ),
    ),
  );
}
