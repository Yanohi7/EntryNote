import 'package:entrynote/core/presentation/palette_labels.dart';
import 'package:entrynote/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/ads/mobile_ads_service.dart';
import '../../../../core/presentation/app_preferences.dart';
import '../../../../core/presentation/widgets/app_ui.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../category/presentation/cubit/category_cubit.dart';
import '../../../entry/presentation/cubit/entry_cubit.dart';
import '../../../entry/presentation/entry_transfer.dart';
import '../../../entry/presentation/pages/private_content_page.dart';
import '../../../premium/presentation/pages/premium_page.dart';
import '../../../../core/presentation/widgets/palette_preview.dart';
import '../widgets/background_settings.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, this.preferences});
  final AppPreferences? preferences;
  AppPreferences get _preferences => preferences ?? appPreferences;
  Future<void> _save(
    BuildContext context,
    Future<void> Function() change,
  ) async {
    try {
      await change();
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!
                .couldNotSaveYourPreferencesPleaseTryAgain,
          ),
        ),
      );
    }
  }

  String _languageName(BuildContext context, AppLanguage language) =>
      switch (language) {
        AppLanguage.system => AppLocalizations.of(context)!.deviceLanguage,
        AppLanguage.english => 'English',
        AppLanguage.ukrainian => 'Українська',
        AppLanguage.spanish => 'Español',
        AppLanguage.german => 'Deutsch',
        AppLanguage.polish => 'Polski',
      };
  Future<void> _chooseLanguage(BuildContext context) async {
    final language = await showDialog<AppLanguage>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text(AppLocalizations.of(context)!.language),
        children: [
          for (final language in AppLanguage.values)
            ListTile(
              title: Text(_languageName(context, language)),
              trailing: language == _preferences.language
                  ? const Icon(Icons.check)
                  : null,
              onTap: () => Navigator.pop(dialog, language),
            ),
        ],
      ),
    );
    if (context.mounted &&
        language != null &&
        language != _preferences.language) {
      await _save(context, () => _preferences.setLanguage(language));
    }
  }

  Future<void> _importStructure(BuildContext context) async {
    if (!await EntryTransfer.importStructure(context) || !context.mounted)
      return;
    await Future.wait([
      context.read<CategoryCubit>().loadCategories(),
      context.read<EntryCubit>().loadEntries(),
    ]);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.structureImported)),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _preferences,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final busy = _preferences.isSaving;
      return Scaffold(
        appBar: AppBar(title: Text(AppLocalizations.of(context)!.settings)),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  ReadablePanel(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.language),
                      title: Text(AppLocalizations.of(context)!.language),
                      subtitle: Text(
                        _languageName(context, _preferences.language),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: busy ? null : () => _chooseLanguage(context),
                    ),
                  ),
                  const SizedBox(height: 28),
                  ReadablePanel(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.shield_outlined,
                        color: colors.primary,
                      ),
                      title: Text(AppLocalizations.of(context)!.security),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => const PrivateContentPage(
                            payload: '',
                            isEditable: false,
                            securitySettings: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  ReadablePanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          AppLocalizations.of(context)!.appBrightnessTheme,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          AppLocalizations.of(context)!
                              .chooseAModeOrFollowYourDevice,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final item in [
                              (
                                ThemeMode.light,
                                AppLocalizations.of(context)!.light,
                                Icons.light_mode_outlined,
                              ),
                              (
                                ThemeMode.dark,
                                AppLocalizations.of(context)!.dark,
                                Icons.dark_mode_outlined,
                              ),
                              (
                                ThemeMode.system,
                                AppLocalizations.of(context)!.system,
                                Icons.brightness_auto_outlined,
                              ),
                            ])
                              ChoiceChip(
                                avatar: Icon(
                                  item.$3,
                                  size: 18,
                                  color: _preferences.mode == item.$1
                                      ? colors.onPrimary
                                      : colors.onSurfaceVariant,
                                ),
                                label: Text(
                                  item.$2,
                                  style: TextStyle(
                                    color: _preferences.mode == item.$1
                                        ? colors.onPrimary
                                        : colors.onSurface,
                                  ),
                                ),
                                selected: _preferences.mode == item.$1,
                                onSelected: busy
                                    ? null
                                    : (_) => _save(
                                        context,
                                        () => _preferences.setMode(item.$1),
                                      ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  ReadablePanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          AppLocalizations.of(context)!.appColorTheme,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        for (final premium in [false, true]) ...[
                          const SizedBox(height: 16),
                          Text(
                            premium
                                ? AppLocalizations.of(context)!.premiumThemes
                                : AppLocalizations.of(context)!.freeThemes,
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: 10),
                          _paletteGrid(context, premium: premium),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  ReadablePanel(
                    child: BackgroundSettings(preferences: _preferences),
                  ),
                  const SizedBox(height: 28),
                  ReadablePanel(
                    child: Column(
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.file_upload_outlined),
                          title: Text(
                            AppLocalizations.of(context)!.exportGeneral,
                          ),
                          onTap: () => EntryTransfer.exportStructure(context),
                        ),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.file_download_outlined),
                          title: Text(
                            AppLocalizations.of(context)!.importGeneral,
                          ),
                          onTap: () => _importStructure(context),
                        ),
                      ],
                    ),
                  ),
                  ListenableBuilder(
                    listenable: entriesAds,
                    builder: (context, _) => !entriesAds.privacyOptionsRequired
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: OutlinedButton(
                              onPressed: () async {
                                if (!await entriesAds.showPrivacyOptions() &&
                                    context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Could not open ad privacy choices.',
                                      ),
                                    ),
                                  );
                                }
                              },
                              child: Text(
                                AppLocalizations.of(context)!.adPrivacyChoices,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _paletteGrid(BuildContext context, {required bool premium}) {
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final minWidth = (premium ? 99 : 72) * scale.clamp(1.0, 2.0);
        final columns = ((constraints.maxWidth + gap) / (minWidth + gap))
            .floor()
            .clamp(1, premium ? 4 : 6);
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: 10,
          children: [
            for (final palette in AppPalette.presets)
              if (palette.isPremium == premium)
                SizedBox(width: width, child: _palette(context, palette)),
          ],
        );
      },
    );
  }

  Widget _palette(BuildContext context, AppPalette palette) {
    final colors = Theme.of(context).colorScheme;
    final selected = _preferences.palette == palette;
    final locked = !_preferences.canUsePalette(palette);
    final name = paletteLabel(context, palette);
    final label = locked
        ? '$name, ${AppLocalizations.of(context)!.premiumRequired}'
        : name;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: InkWell(
          key: ValueKey('theme-${palette.id}'),
          borderRadius: BorderRadius.circular(14),
          onTap: _preferences.isSaving
              ? null
              : () {
                  if (locked) {
                    showPremiumDialog(
                      context,
                      trialTheme: palette,
                      preferences: _preferences,
                    );
                  } else if (!selected) {
                    _save(context, () => _preferences.setPalette(palette));
                  }
                },
          child: ExcludeSemantics(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: selected ? colors.primary : colors.outlineVariant,
                      width: selected ? 2 : 1,
                      strokeAlign: BorderSide.strokeAlignInside,
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      PalettePreview(
                        palette: palette,
                        height: palette.isPremium ? 92 : 58,
                      ),
                      if (locked || selected)
                        Padding(
                          padding: const EdgeInsets.all(4),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: selected ? colors.primary : colors.surface,
                              shape: BoxShape.circle,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                selected ? Icons.check : Icons.lock_outline,
                                size: 14,
                                color: selected
                                    ? colors.onPrimary
                                    : colors.onSurface,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurface,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
