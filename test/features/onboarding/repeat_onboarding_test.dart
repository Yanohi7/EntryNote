import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:entrynote/app/app.dart';
import 'package:entrynote/core/database/database_helper.dart';
import 'package:entrynote/features/onboarding/presentation/screens/onboarding_screen.dart';
import 'package:entrynote/features/profile/data/profile_store.dart';
import 'package:entrynote/features/profile/presentation/widgets/profile_avatar.dart';
import 'package:entrynote/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_categories_repository.dart';
import '../../support/test_entries_repository.dart';

void main() {
  testWidgets('A fresh test launch always opens the introduction', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final photo = File('assets/images/spiderman-bg.jpg').readAsBytesSync();
    final profile = _TestProfile();
    addTearDown(profile.dispose);

    for (var launch = 0; launch < 2; launch++) {
      profile.setTestAvatar(photo);
      await tester.pumpWidget(
        MyApp(
          key: ValueKey(launch),
          entriesRepository: TestEntriesRepository(),
          categoriesRepository: TestCategoriesRepository(),
          repeatOnboarding: true,
          profile: profile,
        ),
      );
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(OnboardingScreen)),
      )!;
      expect(find.text(l10n.onboardingCaptureTitle), findsOneWidget);
      if (launch == 0) {
        await tester.tap(find.text(l10n.next));
        await tester.pumpAndSettle();
        expect(find.text(l10n.onboardingOrganizeTitle), findsOneWidget);
        await tester.tap(find.text(l10n.next));
        await tester.pumpAndSettle();
        expect(find.text(l10n.onboardingPrivacyTitle), findsOneWidget);
        await tester.tap(find.text(l10n.next));
        await tester.pumpAndSettle();
        expect(find.text(l10n.takeYourEntriesWithYou), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(
        find.text(launch == 0 ? l10n.startUsingEntries : l10n.skip),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip(l10n.profile), findsOneWidget);
      final avatar = find.byType(ProfileAvatar);
      expect(
        find.descendant(of: avatar, matching: find.byType(Image)),
        findsOneWidget,
      );
      profile.setTestAvatar(null);
      await tester.pump();
      expect(
        find.descendant(
          of: avatar,
          matching: find.byIcon(Icons.person_outline),
        ),
        findsOneWidget,
      );
    }
  });
}

class _TestProfile extends ProfileStore {
  _TestProfile() : super(DatabaseHelper.instance);

  @override
  Uint8List? avatar;

  void setTestAvatar(Uint8List? bytes) {
    avatar = bytes;
    notifyListeners();
  }
}
