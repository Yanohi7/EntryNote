import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:archive/archive_io.dart' show ZipFileEncoder;
import 'package:entrynote/core/database/database_helper.dart';
import 'package:entrynote/features/category/domain/entities/entry_category.dart';
import 'package:entrynote/features/entry/data/datasources/entry_local_datasource.dart';
import 'package:entrynote/features/entry/data/datasources/entry_photo_storage.dart';
import 'package:entrynote/features/entry/data/entry_transfer_file.dart';
import 'package:entrynote/features/entry/domain/entities/entry.dart';
import 'package:entrynote/features/entry/domain/entities/media_attachment.dart';
import 'package:entrynote/features/entry/presentation/entry_file_inbox.dart';
import 'package:entrynote/features/entry/presentation/entry_transfer.dart';
import 'package:entrynote/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  late Directory temporary;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp(
      'entrynote-transfer-test-',
    );
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProvider,
      (_) async => temporary.path,
    );
  });

  tearDown(() async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(pathProvider, null);
    await temporary.delete(recursive: true);
  });

  test('a failed system file handoff can be discarded safely', () async {
    await expectLater(EntryFileInbox.instance.discard(''), completes);
  });

  testWidgets(
    'a repeated import requires two confirmations before selecting a destination',
    (tester) async {
      final helper = DatabaseHelper.forTesting(inMemoryDatabasePath);
      addTearDown(helper.close);
      late File source;
      await tester.runAsync(() async {
        final time = DateTime.utc(2026);
        final entry = Entry(
          categoryId: 1,
          title: 'Memo',
          content: 'text',
          createdAt: time,
          updatedAt: time,
        );
        source = await EntryTransferFile.export(entry);
        final package = await EntryTransferFile.read(source.path);
        try {
          final data = EntryLocalDataSourceImpl(helper);
          await data.importTransfer(
            transferId: await EntryTransferFile.receiptId(
              source.path,
              package.transferId,
            ),
            categories: const [],
            entries: [(categoryIndex: null, entry: entry)],
            inboxName: null,
            allowRepeat: false,
          );
        } finally {
          await package.dispose();
        }
      });
      await tester.pumpWidget(
        RepositoryProvider<DatabaseHelper>.value(
          value: helper,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () =>
                      EntryTransfer.import(context, incoming: source.path),
                  child: const Text('Open test archive'),
                ),
              ),
            ),
          ),
        ),
      );

      Future<void> waitForLabel(String label) async {
        for (var attempt = 0; attempt < 75; attempt++) {
          await tester.runAsync(
            () async => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 30));
          if (find.text(label).evaluate().isNotEmpty) return;
        }
        expect(find.text(label), findsOneWidget);
      }

      await tester.tap(find.text('Open test archive'));
      await waitForLabel('This copy was already imported');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Import anyway'));
      await waitForLabel('Confirm repeat import');
      expect(find.text('Import directly'), findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Import anyway').last);
      await waitForLabel('Import directly');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Import directly'));
      var titles = <String?>[];
      for (var attempt = 0; attempt < 75; attempt++) {
        await tester.pump(const Duration(milliseconds: 30));
        final entries = await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return EntryLocalDataSourceImpl(helper).getEntries();
        });
        titles = entries!.map((entry) => entry.title).toList();
        if (titles.length == 2) break;
      }
      expect(titles, unorderedEquals(['Memo', 'Memo (1)']));
      await tester.pump(const Duration(milliseconds: 300));
    },
  );

  test(
    'category ZIP retains folders and independently importable entries',
    () async {
      final attachment = await File(p.join(temporary.path, 'list.txt'))
          .writeAsString('shopping list');
      final timestamp = DateTime.utc(2026, 1, 1);
      final first = Entry(
        categoryId: 2,
        title: 'List',
        content: 'Entry text',
        createdAt: timestamp,
        updatedAt: timestamp,
        isFavorite: true,
        attachments: [
          MediaAttachment(
            fileType: 'document',
            fileName: 'list.txt',
            localPath: attachment.path,
          ),
        ],
      );
      final file = await EntryTransferFile.exportCategory(
        const [
          EntryCategory(id: 1, name: 'Notes'),
          EntryCategory(id: 2, name: 'Work', parentId: 1),
          EntryCategory(id: 3, name: 'Empty', parentId: 2),
        ],
        [
          (entry: first, privateContent: 'sealed', privateEnvelope: 'envelope'),
          (
            entry: first.copyWith(title: 'list'),
            privateContent: '',
            privateEnvelope: null,
          ),
        ],
      );

      expect(p.basename(file.path), 'Notes.zip');
      final archive = ZipDecoder().decodeBytes(
        await file.readAsBytes(),
        verify: true,
      );
      expect(
        archive.files.map((file) => file.name.replaceFirst(RegExp(r'/$'), '')),
        unorderedEquals([
          'Notes',
          'Notes/Work',
          'Notes/Work/Empty',
          'Notes/Work/List.entrynote',
          'Notes/Work/list (2).entrynote',
          'entrynote-category.json',
        ]),
      );
      final entryFile = archive.findFile('Notes/Work/List.entrynote')!;
      final extracted = await File(p.join(temporary.path, 'List.entrynote'))
          .writeAsBytes(entryFile.readBytes()!);
      final imported = await EntryTransferFile.read(extracted.path);
      try {
        expect(imported.title, 'List');
        expect(imported.content, 'Entry text');
        expect(imported.isFavorite, isTrue);
        expect(imported.privateContent, 'sealed');
        expect(imported.privateEnvelope, 'envelope');
        expect(
          await File(imported.attachments.single.localPath).readAsString(),
          'shopping list',
        );
      } finally {
        await imported.dispose();
      }
    },
  );

  test(
    'round-trips 100 nested subcategories and confirms repeat copies',
    () async {
      final source = await EntryTransferFile.exportCategory(
        [
          const EntryCategory(id: 1, name: 'Дерево'),
          for (var id = 2; id <= 101; id++)
            EntryCategory(id: id, name: 'Рівень $id', parentId: id - 1),
          const EntryCategory(id: 102, name: 'Окрема гілка', parentId: 1),
          const EntryCategory(id: 103, name: 'Порожня гілка', parentId: 51),
        ],
        [
          (
            entry: Entry(
              categoryId: 101,
              title: 'Deep note',
              content: 'Kept in the deepest category',
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
            privateContent: '',
            privateEnvelope: null,
          ),
        ],
      );
      final archive = await EntryTransferFile.readCategory(source.path);
      addTearDown(archive.dispose);
      expect(archive.categories, hasLength(103));
      expect(archive.categories[100].parentIndex, 99);
      expect(archive.categories[101].parentIndex, 0);
      expect(archive.categories[102].parentIndex, 50);
      final item = archive.entries.single;
      expect(item.categoryIndex, 100);

      final helper = DatabaseHelper.forTesting(inMemoryDatabasePath);
      addTearDown(helper.close);
      final data = EntryLocalDataSourceImpl(helper);
      final entries = [
        (
          categoryIndex: item.categoryIndex,
          entry: item.entry.toDraft(
            categoryId: item.categoryIndex,
            categoryName: archive.categories.last.name,
            privateContent: '',
            attachments: const [],
          ),
        ),
      ];
      final transferId = await EntryTransferFile.receiptId(
        source.path,
        archive.transferId,
      );
      final imported = await data.importTransfer(
        transferId: transferId,
        categories: archive.categories,
        entries: entries,
        inboxName: null,
        allowRepeat: false,
      );
      final skipped = await data.importTransfer(
        transferId: transferId,
        categories: archive.categories,
        entries: entries,
        inboxName: null,
        allowRepeat: false,
      );
      expect(skipped, isNull);
      final repeated = await data.importTransfer(
        transferId: transferId,
        categories: archive.categories,
        entries: entries,
        inboxName: null,
        allowRepeat: true,
      );
      final db = await helper.database;
      expect(repeated?.categoryId, imported?.categoryId);
      final saved = await data.getEntries();
      expect(saved, hasLength(2));
      expect(
        saved.map((entry) => entry.categoryName),
        everyElement('Рівень 101'),
      );
      expect(saved.map((entry) => entry.categoryId).toSet(), hasLength(1));
      expect(
        saved.map((entry) => entry.title),
        unorderedEquals(['Deep note', 'Deep note (1)']),
      );
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    },
  );

  test(
    'rejects an ordinary ZIP without an EntryNote category manifest',
    () async {
      final path = p.join(temporary.path, 'ordinary.zip');
      final zip = ZipFileEncoder()..create(path, level: ZipFileEncoder.store);
      zip.addArchiveFile(ArchiveFile.noCompress('readme.txt', 2, [79, 75]));
      zip.closeSync();
      await expectLater(
        EntryTransferFile.readCategory(path),
        throwsA(EntryTransferFailure.invalidCategory),
      );
      await expectLater(
        EntryStructureFile.inspect(path),
        throwsA(EntryTransferFailure.invalidStructure),
      );
    },
  );

  test(
    'full structure import stages media once and reuses a renamed inbox',
    () async {
      final source = await File(p.join(temporary.path, 'notes.txt'))
          .writeAsString('stream me');
      final now = DateTime.utc(2026);
      final export = await EntryStructureFile.export(
        const [
          EntryCategory(id: 10, name: 'Work'),
          EntryCategory(id: 20, name: 'Personal'),
          EntryCategory(id: 30, name: 'Notes', parentId: 10),
          EntryCategory(id: 40, name: 'Notes', parentId: 20),
        ],
        [
          (
            entry: Entry(
              categoryId: 30,
              title: 'Memo',
              content: 'Body',
              createdAt: now,
              updatedAt: now,
              attachments: [
                MediaAttachment(
                  fileType: 'document',
                  fileName: 'notes.txt',
                  localPath: source.path,
                ),
              ],
            ),
            privateContent: '',
            privateEnvelope: null,
          ),
        ],
        destination: p.join(temporary.path, 'all.zip'),
      );
      final spec = await EntryStructureFile.inspect(export.path);
      final renamedZip = await export.copy(
        p.join(temporary.path, 'renamed.zip'),
      );
      expect(
        (await EntryStructureFile.inspect(renamedZip.path)).transferId,
        spec.transferId,
      );
      expect(spec.categories.map((c) => c.parentIndex), [null, null, 0, 1]);

      final helper = DatabaseHelper.forTesting(inMemoryDatabasePath);
      addTearDown(helper.close);
      final data = EntryLocalDataSourceImpl(helper);
      final session = EntryTransferFile.newTransferId();
      await data.beginStructureImport(session);
      final staged = await spec.stageAttachments(export.path, session);
      final attachment = staged.entries.single.entry.attachments.single;
      expect(
        p.dirname(attachment.localPath),
        structureAttachmentFolder(temporary.path, 'document', session).path,
      );
      expect(await File(attachment.localPath).readAsString(), 'stream me');
      final notes = [
        (
          categoryIndex: staged.entries.single.categoryIndex,
          entry: staged.entries.single.entry.toDraft(
            categoryId: 0,
            privateContent: '',
            attachments: [attachment],
          ),
        ),
      ];
      final first = await data.importTransfer(
        transferId: 'archive:${spec.transferId}',
        categories: spec.categories,
        entries: notes,
        inboxName: 'Import',
        allowRepeat: false,
        stagingSession: session,
      );
      final db = await helper.database;
      expect(await db.query('entry_import_staging'), isEmpty);
      await data.endStructureImport(session, committed: true);
      expect(
        (await data.getEntries()).single.attachments.single.localPath,
        attachment.localPath,
      );
      await db.update(
        'categories',
        {'name': 'Later'},
        where: 'id = ?',
        whereArgs: [first!.categoryId],
      );
      expect((await data.importInbox())?.name, 'Later');
      final second = await data.importTransfer(
        transferId: 'other',
        categories: const [],
        entries: [
          (
            categoryIndex: null,
            entry: notes.single.entry.copyWith(attachments: const []),
          ),
        ],
        inboxName: 'Import',
        allowRepeat: false,
      );
      expect(second?.categoryId, first.categoryId);
      expect(second?.lastEntry?.categoryName, 'Later');
      expect(
        await db.query('categories', where: 'name = ?', whereArgs: ['Import']),
        isEmpty,
      );

      final interrupted = EntryTransferFile.newTransferId();
      await db.insert('entry_import_staging', {'session_id': interrupted});
      final interruptedCopy = await spec.stageAttachments(
        export.path,
        interrupted,
      );
      await data.discardInterruptedImports();
      expect(
        await File(
          interruptedCopy.entries.single.entry.attachments.single.localPath,
        ).exists(),
        isFalse,
      );
      expect(await File(attachment.localPath).exists(), isTrue);

      final corruptBytes = await export.readAsBytes();
      final body = latin1.decode(corruptBytes).indexOf('stream me');
      expect(body, isNonNegative);
      corruptBytes[body] ^= 1;
      final corrupt = await File(p.join(temporary.path, 'corrupt.zip'))
          .writeAsBytes(corruptBytes);
      final failedSession = EntryTransferFile.newTransferId();
      await data.beginStructureImport(failedSession);
      await expectLater(
        spec.stageAttachments(corrupt.path, failedSession),
        throwsA(EntryTransferFailure.invalidStructure),
      );
      await data.endStructureImport(failedSession, committed: false);
      expect(
        await structureAttachmentFolder(
          temporary.path,
          'document',
          failedSession,
        ).exists(),
        isFalse,
      );
      expect(await data.getEntries(), hasLength(2));
    },
  );
}
