import 'package:flutter/widgets.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_palette.dart';

String paletteLabel(BuildContext context, AppPalette palette) {
  final l10n = AppLocalizations.of(context)!;
  return switch (palette.id) {
    'graphite' => l10n.graphite,
    'blue' => l10n.blue,
    'green' => l10n.green,
    'purple' => l10n.purple,
    'slate' => l10n.slate,
    'sage' => l10n.sage,
    'linen' => l10n.linen,
    'bubbles' => l10n.bubbles,
    'stars' => l10n.stars,
    'bows' => l10n.bows,
    'ocean' => l10n.ocean,
    'forest' => l10n.forest,
    'geometry' => l10n.geometry,
    'dusk' => l10n.dusk,
    'rose' => l10n.rose,
    'coral' => l10n.coral,
    'teal' => l10n.teal,
    'notebook' => l10n.notebook,
    'honey' => l10n.honey,
    'indigo' => l10n.indigo,
    'berry' => l10n.berry,
    'aurora' => l10n.aurora,
    'eclipse' => l10n.eclipse,
    'dunes' => l10n.dunes,
    'alpine' => l10n.alpine,
    'sakura' => l10n.sakura,
    'terrazzo' => l10n.terrazzo,
    'blueprint' => l10n.blueprint,
    _ => palette.name,
  };
}
