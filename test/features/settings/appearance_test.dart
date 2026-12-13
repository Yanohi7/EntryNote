import 'package:entrynote/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:entrynote/core/presentation/widgets/palette_preview.dart';
import 'package:entrynote/core/presentation/widgets/wallpaper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:entrynote/core/presentation/app_preferences.dart';
import 'package:entrynote/core/theme/app_theme.dart';
import 'package:entrynote/core/theme/app_palette.dart';
import 'package:entrynote/features/settings/presentation/pages/settings_page.dart';
import 'package:entrynote/features/premium/presentation/pages/premium_page.dart';

import '../../support/test_preferences_storage.dart';

void main() {
  test('Every palette styles buttons and toolbar icons in both modes', () {
    for (final mode in Brightness.values) {
      final accents = <Color>{};
      for (final palette in AppPalette.presets) {
        final theme = AppTheme.build(mode, palette: palette);
        final accent = theme.colorScheme.primary;
        final enabled = <WidgetState>{};
        expect(
          theme.filledButtonTheme.style!.backgroundColor!.resolve(enabled),
          accent,
        );
        expect(theme.floatingActionButtonTheme.backgroundColor, accent);
        expect(
          theme.iconButtonTheme.style!.foregroundColor!.resolve(enabled),
          accent,
        );
        expect(
          theme.outlinedButtonTheme.style!.foregroundColor!.resolve(enabled),
          accent,
        );
        expect(
          theme.textButtonTheme.style!.foregroundColor!.resolve(enabled),
          accent,
        );
        expect(theme.appBarTheme.actionsIconTheme!.color, accent);
        expect(theme.chipTheme.selectedColor, accent);
        expect(
          accents.add(accent),
          isTrue,
          reason: 'Duplicate button color for ${palette.id} in $mode',
        );
      }
    }
  });

  testWidgets(
    'Free wallpapers are solid and the patterned designs are premium',
    (tester) async {
      final free = AppPalette.presets.where((palette) => !palette.isPremium);
      expect(free.map((p) => p.id), contains('blue'));
      expect(free.map((p) => p.id), isNot(contains('notebook')));
      expect(free.map((p) => p.id), isNot(contains('honey')));
      for (final mode in Brightness.values) {
        final backgrounds = <Color>{};
        for (final palette in AppPalette.presets) {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: ThemeWallpaper(
                style: palette.backgroundStyle,
                brightness: mode,
              ),
            ),
          );
          final wallpaper = find.byType(ThemeWallpaper);
          if (palette.isPremium) {
            expect(
              find.descendant(
                of: wallpaper,
                matching: find.byType(CustomPaint),
              ),
              findsOneWidget,
              reason: palette.id,
            );
          } else {
            final child = tester.firstWidget(
              find.descendant(of: wallpaper, matching: find.byType(ColoredBox)),
            ) as ColoredBox;
            expect(backgrounds.add(child.color), isTrue, reason: palette.id);
            expect(
              find.descendant(
                of: wallpaper,
                matching: find.byType(CustomPaint),
              ),
              findsNothing,
            );
            expect(
              find.descendant(
                of: wallpaper,
                matching: find.byType(DecoratedBox),
              ),
              findsNothing,
            );
          }
        }
      }
    },
  );

  test('Panels keep foreground contrast at the minimum opacity', () {
    for (final palette in AppPalette.presets) {
      for (final brightness in Brightness.values) {
        final theme = AppTheme.build(
          brightness,
          palette: palette,
          surfaceOpacity: 0.25,
        );
        final colors = theme.colorScheme;
        for (final photo in [
          Colors.black,
          Colors.white,
          Colors.blue,
          Colors.orange,
        ]) {
          for (final panel in [
            theme.cardTheme.color!,
            theme.appBarTheme.backgroundColor!,
          ]) {
            final background = Color.alphaBlend(
              panel,
              photo,
            ).computeLuminance();
            for (final ink in [
              colors.onSurface,
              colors.onSurfaceVariant,
              colors.primary,
            ]) {
              final foreground = ink.computeLuminance();
              final contrast = foreground > background
                  ? (foreground + 0.05) / (background + 0.05)
                  : (background + 0.05) / (foreground + 0.05);
              expect(
                contrast,
                greaterThanOrEqualTo(4.5),
                reason: '${palette.id}, $brightness',
              );
            }
          }
        }
      }
    }
  });

  testWidgets(
    'Color selection persists; a locked theme opens Premium without selecting it',
    (tester) async {
      final preferences = AppPreferences(storage: TestPreferencesStorage());
      addTearDown(preferences.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),

          theme: AppTheme.light,
          home: SettingsPage(preferences: preferences),
        ),
      );
      expect(find.text('App Brightness Theme'), findsOneWidget);
      expect(find.text('Accent color'), findsNothing);
      expect(find.text('Background'), findsNothing);
      await tester.ensureVisible(find.byKey(const ValueKey('theme-sage')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('theme-sage')));
      await tester.pumpAndSettle();
      expect(preferences.palette.id, 'sage');
      await tester.ensureVisible(find.byKey(const ValueKey('theme-ocean')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('theme-ocean')));
      await tester.pumpAndSettle();
      expect(find.byType(PremiumDialog), findsOneWidget);
      expect(preferences.palette.id, 'sage');
      expect(preferences.isPremium, isFalse);
      final previews = tester.widgetList<PalettePreview>(
        find.descendant(
          of: find.byType(PremiumDialog),
          matching: find.byType(PalettePreview),
        ),
      );
      expect(previews.map((preview) => preview.brightness), [
        Brightness.light,
        Brightness.dark,
      ]);
      expect(
        previews.every((preview) => preview.palette.id == 'ocean'),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Settings and Premium fit narrow windows, dark mode and large text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final preferences = AppPreferences(storage: TestPreferencesStorage());
      addTearDown(preferences.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),

          theme: AppTheme.dark.copyWith(platform: TargetPlatform.iOS),
          home: SettingsPage(preferences: preferences),
        ),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('theme-ocean')),
        200,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('theme-ocean')));
      await tester.pumpAndSettle();
      expect(find.byType(PremiumDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
