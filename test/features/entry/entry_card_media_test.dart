import 'dart:io';

import 'package:entrynote/core/presentation/app_preferences.dart';
import 'package:entrynote/features/entry/domain/entities/media_attachment.dart';
import 'package:entrynote/features/entry/presentation/entry_playback.dart';
import 'package:entrynote/features/entry/presentation/widgets/entries_grid.dart';
import 'package:entrynote/features/entry/presentation/widgets/entry_audio_player.dart';
import 'package:entrynote/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/test_entries_repository.dart';

class _Playback extends EntryPlayback {
  MediaAttachment? current;
  bool playing = false;
  @override
  MediaAttachment? get track => current;
  @override
  bool get isPlaying => playing;
  @override
  Duration get duration => const Duration(seconds: 65);
  @override
  Future<bool> toggle(MediaAttachment file) async {
    playing = current != file || !playing;
    current = file;
    notifyListeners();
    return true;
  }
}

const photoPath = 'test/data/media/workspace.jpg';
final files = [
  for (var i = 1; i <= 5; i++)
    MediaAttachment(
      fileName: '$i.jpg',
      fileType: 'photo',
      localPath: photoPath,
      displayName: 'Caption $i',
    ),
  for (var i = 1; i <= 2; i++)
    MediaAttachment(
      fileName: 'Recording $i',
      fileType: 'audio',
      localPath: '$i.wav',
    ),
  const MediaAttachment(
    fileName: 'Report.pdf',
    fileType: 'document',
    localPath: 'report.pdf',
    fileSize: 2048,
  ),
  const MediaAttachment(
    fileName: 'Clip.mp4',
    fileType: 'video',
    localPath: 'clip.mp4',
    fileSize: 1048576,
  ),
];

void main() {
  late _Playback player;
  int opened = 0;
  int reads = 0;
  setUp(() {
    player = _Playback();
    opened = reads = 0;
    const channel = MethodChannel('entries/audio_metadata');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          reads++;
          return 65000;
        });
    addTearDown(player.dispose);
  });
  Future<void> show(
    WidgetTester tester,
    NoteCardSize size, {
    double scale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    if (size == NoteCardSize.large || size == NoteCardSize.feed) {
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      final context = tester.element(find.byType(ScaffoldMessenger));
      final image = FileImage(File(photoPath));
      final limit = size == NoteCardSize.feed ? 1600 : 640;
      await tester.runAsync(() async {
        await precacheImage(
          ResizeImage(
            image,
            width: limit,
            height: limit,
            policy: ResizeImagePolicy.fit,
          ),
          context,
        );
        if (context.mounted) await precacheImage(image, context);
      });
    }
    await tester.pumpWidget(
      ChangeNotifierProvider<EntryPlayback>.value(
        value: player,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(320, 720),
              textScaler: TextScaler.linear(scale),
            ),
            child: Scaffold(
              body: Column(
                children: [
                  const EntryMiniPlayer(),
                  Expanded(
                    child: CustomScrollView(
                      slivers: [
                        EntriesGrid(
                          entries: [
                            sampleEntry(1).copyWith(
                              attachments: files,
                              privateContent: 'encrypted sentinel',
                            ),
                            for (var i = 2; i <= 17; i++)
                              sampleEntry(i).copyWith(content: 'Short'),
                          ],
                          enabled: true,
                          cardSize: size,
                          onOpen: (_) => opened++,
                          onActions: (_) {},
                          onFavorite: (_) {},
                          onPin: (_) {},
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('encrypted sentinel'), findsNothing);
    expect(tester.takeException(), isNull);
  }

  testWidgets(
    'Large opens the gallery, switches tracks and keeps playing offscreen',
    (tester) async {
      await show(tester, NoteCardSize.large);
      expect(find.byType(Image), findsNWidgets(3));
      expect(find.text('1:05'), findsOneWidget);
      await tester.tap(find.text('+2'));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsWidgets);
      expect(find.text('3 / 5'), findsOneWidget);
      await tester.tap(find.byTooltip('Close image'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Next recording'));
      await tester.pumpAndSettle();
      expect(find.text('Recording 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Play audio'));
      await tester.pumpAndSettle();
      expect(player.track?.localPath, '2.wav');
      await tester.tap(find.byTooltip('Previous recording'));
      await tester.pumpAndSettle();
      expect(player.track?.localPath, '1.wav');
      expect(reads, 2);
      expect(find.byTooltip('Pause audio'), findsNWidgets(2));
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -1100));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Pause audio'), findsOneWidget);
      expect(player.isPlaying, isTrue);
      expect(opened, 0);
    },
  );
  testWidgets('Feed swipes photos, expands text and exposes all files', (
    tester,
  ) async {
    await show(tester, NoteCardSize.feed);
    expect(find.text('1 / 5'), findsOneWidget);
    expect(find.text('Caption 1'), findsOneWidget);
    expect(find.byTooltip('Play audio'), findsNWidgets(2));
    expect(find.text('Report.pdf'), findsOneWidget);
    expect(find.textContaining('2 KB'), findsOneWidget);
    expect(find.byIcon(Icons.picture_as_pdf_outlined), findsOneWidget);
    expect(find.byTooltip('Play video'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 5'), findsOneWidget);
    expect(find.text('Caption 2'), findsOneWidget);
    expect(opened, 0);
    await tester.tap(find.text('Read more'));
    await tester.pumpAndSettle();
    expect(opened, 1);
    await tester.ensureVisible(find.byTooltip('Play audio').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Play audio').last);
    await tester.pumpAndSettle();
    expect(player.track?.localPath, '2.wav');
    expect(opened, 1);
    await tester.tap(find.byTooltip('Pause audio').first);
    await tester.pumpAndSettle();
    expect(player.isPlaying, isFalse);
    await show(tester, NoteCardSize.large);
    expect(find.text('Recording 2'), findsNWidgets(2));
    expect(find.text('0:00 / 1:05'), findsNWidgets(2));
  });
  testWidgets(
    'Standard stays text only and compact counts files without decoding them',
    (tester) async {
      await show(tester, NoteCardSize.standard);
      expect(find.byType(Image), findsNothing);
      expect(find.byTooltip('Play audio'), findsNothing);
      expect(
        tester.widget<Text>(find.textContaining('Ideas for').first).maxLines,
        3,
      );
      await show(tester, NoteCardSize.compact);
      expect(
        tester.widget<Text>(find.textContaining('Ideas for').first).maxLines,
        1,
      );
      expect(find.text('5'), findsOneWidget);
      expect(find.text('2'), findsNWidgets(2));
      expect(reads, 0);
    },
  );
  testWidgets('Media layouts handle enlarged text on a narrow phone', (
    tester,
  ) async {
    for (final size in [
      NoteCardSize.compact,
      NoteCardSize.large,
      NoteCardSize.feed,
    ]) {
      await show(tester, size, scale: 2);
    }
  });
}
