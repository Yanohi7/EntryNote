// Execute entry SQL queries and writes and retrieve category details for saved entries

import 'package:sqflite/sqflite.dart';

import '../../../../core/database/database_helper.dart';
import '../../domain/entities/entry.dart';
import '../../domain/entities/media_attachment.dart';
import '../entry_transfer_file.dart';
import 'entry_photo_storage.dart';
import '../model/entry_model.dart';

/// The entry feature accesses local storage through this datasource
abstract class EntryLocalDataSource {
  Future<List<EntryModel>> getEntries({int? categoryId});
  Future<EntryModel> getEntryById(int id);
  Future<({int id, String name})> getDefaultCategory();
  Future<int> insertEntry(EntryModel entry);
  Future<void> updateEntry(EntryModel entry);
  Future<void> updateEntryFlags(int id, {bool? pinned, bool? favorite});
  Future<void> deleteEntry(int id);
}

class EntryLocalDataSourceImpl implements EntryLocalDataSource {
  static final _activeStructureImports = <String>{};
  final DatabaseHelper
  dbHelper; // Receive the dependency through the constructor
  EntryLocalDataSourceImpl(this.dbHelper);

  // JOIN includes the actual category name without changing the table schema
  static const _select = '''
    SELECT entries.*, categories.name AS category_name
    FROM entries JOIN categories ON entries.category_id = categories.id
  ''';

  @override
  Future<List<EntryModel>> getEntries({int? categoryId}) async {
    final db = await dbHelper.database; // Open the database only when needed
    final userId = await dbHelper.workspaceUserId();
    final categoryFilter = categoryId == null
        ? ''
        : ' AND entries.category_id = ?';
    final maps = await db.rawQuery(
      '$_select WHERE entries.is_deleted = 0 AND categories.user_id = ?'
      '$categoryFilter'
      ' ORDER BY entries.is_pinned DESC, entries.updated_at DESC, entries.id DESC',
      [userId, ?categoryId], // Pass values separately from SQL
    );
    if (maps.isEmpty) return [];
    final attachments = await db.rawQuery(
      'SELECT media_attachments.* FROM media_attachments '
      'JOIN entries ON entries.id = media_attachments.entry_id '
      'JOIN categories ON categories.id = entries.category_id '
      'WHERE media_attachments.is_deleted = 0 AND entries.is_deleted = 0 AND categories.user_id = ?'
      '$categoryFilter ORDER BY media_attachments.id',
      [userId, ?categoryId],
    );
    final byEntry = <int, List<MediaAttachment>>{};
    for (final row in attachments) {
      final attachment = _attachmentFromRow(row);
      (byEntry[attachment.entryId!] ??= []).add(attachment);
    }
    return [
      for (final row in maps)
        EntryModel.fromMap(row, attachments: byEntry[row['id']] ?? const []),
    ];
  }

  @override
  Future<EntryModel> getEntryById(int id) async {
    final db = await dbHelper.database;
    final rows = await db.rawQuery(
      '$_select WHERE entries.id = ? AND entries.is_deleted = 0 AND categories.user_id = ?',
      [id, await dbHelper.workspaceUserId()],
    );
    if (rows.isEmpty) throw StateError('Entry not found.');
    final attachments = await db.query(
      'media_attachments',
      where: 'entry_id = ? AND is_deleted = 0',
      whereArgs: [id],
    );
    return EntryModel.fromMap(
      rows.single,
      attachments: attachments.map(_attachmentFromRow).toList(),
    );
  }

  @override
  Future<({int id, String name})> getDefaultCategory() async {
    final id = await dbHelper
        .ensureDefaultCategory(); // Prepare the foreign key before INSERT
    final db = await dbHelper.database;
    final rows = await db.query('categories', where: 'id = ?', whereArgs: [id]);
    // An existing default category may have a different name from General
    return (id: id, name: rows.single['name'] as String);
  }

  @override
  Future<int> insertEntry(EntryModel entry) async {
    final db = await dbHelper.database;
    final userId = await dbHelper.workspaceUserId();
    return db.transaction((txn) async {
      await _requireCategory(txn, entry.categoryId, userId);
      return _insertEntry(txn, entry);
    });
  }

  Future<({int id, String name})?> importInbox() async {
    final db = await dbHelper.database;
    return _findImportInbox(db, await dbHelper.workspaceUserId());
  }

  Future<({int id, String name})?> _findImportInbox(
    DatabaseExecutor db,
    int userId,
  ) async {
    final rows = await db.rawQuery(
      '''
      SELECT categories.id, categories.name
      FROM entry_import_inboxes JOIN categories
        ON categories.id = entry_import_inboxes.category_id
       AND categories.user_id = entry_import_inboxes.user_id
      WHERE entry_import_inboxes.user_id = ? AND categories.is_deleted = 0
    ''',
      [userId],
    );
    if (rows.isEmpty) return null;
    return (id: rows.single['id'] as int, name: rows.single['name'] as String);
  }

  Future<bool> hasImported(String transferId) async {
    final db = await dbHelper.database;
    return _hasImported(db, await dbHelper.workspaceUserId(), transferId);
  }

  Future<bool> _hasImported(
    DatabaseExecutor db,
    int userId,
    String transferId,
  ) async => (await db.query(
    'entry_import_receipts',
    columns: ['user_id'],
    where: 'user_id = ? AND transfer_id = ?',
    whereArgs: [userId, transferId],
    limit: 1,
  )).isNotEmpty;

  Future<void> beginStructureImport(String session) async {
    _activeStructureImports.add(session);
    try {
      final db = await dbHelper.database;
      await db.insert('entry_import_staging', {'session_id': session});
    } catch (_) {
      _activeStructureImports.remove(session);
      rethrow;
    }
  }

  Future<void> endStructureImport(
    String session, {
    required bool committed,
  }) async {
    try {
      if (!committed) await _discardStructureImports(session: session);
    } finally {
      _activeStructureImports.remove(session);
    }
  }

  Future<void> discardInterruptedImports() => _discardStructureImports();

  Future<void> _discardStructureImports({String? session}) async {
    final db = await dbHelper.database;
    final rows = await db.query(
      'entry_import_staging',
      where: session == null ? null : 'session_id = ?',
      whereArgs: session == null ? null : [session],
    );
    for (final row in rows) {
      final id = row['session_id'] as String;
      if (session == null && _activeStructureImports.contains(id)) continue;
      await const EntryPhotoStorage().discardStructureImport(id);
      await db.delete(
        'entry_import_staging',
        where: 'session_id = ?',
        whereArgs: [id],
      );
    }
  }

  Future<({int? categoryId, Entry? lastEntry})?> importTransfer({
    required String transferId,
    required List<TransferCategory> categories,
    required List<({int? categoryIndex, Entry entry})> entries,
    required String? inboxName,
    required bool allowRepeat,
    String? stagingSession,
  }) async {
    final db = await dbHelper.database;
    final userId = await dbHelper.workspaceUserId();
    final defaultId =
        categories.isEmpty && entries.isNotEmpty && inboxName == null
        ? await dbHelper.ensureDefaultCategory()
        : null;
    return db.transaction((txn) async {
      if (!allowRepeat && await _hasImported(txn, userId, transferId))
        return null;

      final children = <int?, Map<String, int>>{};
      final categoryNames = <int, String>{};
      for (final row in await txn.query(
        'categories',
        columns: ['id', 'parent_id', 'name'],
        where: 'user_id = ? AND is_deleted = 0',
        whereArgs: [userId],
        orderBy: 'id',
      )) {
        final id = row['id'] as int;
        final name = row['name'] as String;
        categoryNames[id] = name;
        children
            .putIfAbsent(row['parent_id'] as int?, () => {})
            .putIfAbsent(name.toLowerCase(), () => id);
      }

      final now = DateTime.now().toIso8601String();
      Future<int> addCategory(String name, int? parent) async {
        final id = await txn.insert('categories', {
          'user_id': userId,
          'name': name,
          'parent_id': parent,
          'created_at': now,
          'updated_at': now,
        });
        categoryNames[id] = name;
        children.putIfAbsent(parent, () => {})[name.toLowerCase()] = id;
        return id;
      }

      int? inbox;
      if (inboxName != null) {
        inbox = (await _findImportInbox(txn, userId))?.id;
        if (inbox == null) {
          final existing = children[null] ?? const <String, int>{};
          inbox = await addCategory(
            _availableName(inboxName, existing.containsKey),
            null,
          );
          await txn.insert('entry_import_inboxes', {
            'user_id': userId,
            'category_id': inbox,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }

      final ids = <int>[];
      for (final category in categories) {
        final parentIndex = category.parentIndex;
        final parent = parentIndex == null ? inbox : ids[parentIndex];
        final existing = children[parent]?[category.name.toLowerCase()];
        ids.add(existing ?? await addCategory(category.name, parent));
      }

      final titles = <int, Set<String>>{};
      Entry? lastEntry;
      for (final item in entries) {
        final index = item.categoryIndex;
        final categoryId = index == null ? (inbox ?? defaultId)! : ids[index];
        var used = titles[categoryId];
        if (used == null) {
          used =
              (await txn.query(
                    'entries',
                    columns: ['title'],
                    where: 'category_id = ? AND is_deleted = 0',
                    whereArgs: [categoryId],
                  ))
                  .map((row) => (row['title'] as String? ?? '').toLowerCase())
                  .toSet();
          titles[categoryId] = used;
        }
        final title = _availableName(item.entry.title ?? '', used.contains);
        used.add(title.toLowerCase());
        final entry = item.entry.copyWith(
          categoryId: categoryId,
          categoryName: categoryNames[categoryId]!,
          title: title,
        );
        final id = await _insertEntry(txn, EntryModel.fromEntity(entry));
        lastEntry = entry.copyWith(id: id);
      }
      await txn.insert('entry_import_receipts', {
        'user_id': userId,
        'transfer_id': transferId,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      if (stagingSession != null) {
        await txn.delete(
          'entry_import_staging',
          where: 'session_id = ?',
          whereArgs: [stagingSession],
        );
      }
      return (
        categoryId: inbox ?? ids.firstOrNull ?? defaultId,
        lastEntry: lastEntry,
      );
    });
  }

  static String _availableName(
    String original,
    bool Function(String) contains,
  ) {
    var name = original;
    for (var suffix = 1; contains(name.toLowerCase()); suffix++) {
      name = original.isEmpty ? '($suffix)' : '$original ($suffix)';
    }
    return name;
  }

  Future<int> _insertEntry(Transaction txn, EntryModel entry) async {
    final id = await txn.insert('entries', entry.toMap());
    if (entry.attachments.isNotEmpty) {
      final batch = txn.batch();
      _upsertAttachments(batch, id, entry.attachments);
      await batch.commit(noResult: true);
    }
    return id;
  }

  @override
  Future<void> updateEntry(EntryModel entry) async {
    final db = await dbHelper.database;
    final userId = await dbHelper.workspaceUserId();
    final removed = await db.transaction((txn) async {
      await _requireCategory(txn, entry.categoryId, userId);
      final count = await txn.update(
        'entries',
        entry.toMap(),
        where: 'id = ? AND is_deleted = 0 AND category_id IN (SELECT id FROM categories WHERE user_id = ?)',
        whereArgs: [entry.id, userId],
      );
      if (count != 1) throw StateError('Entry not found.');
      final keptPaths = entry.attachments.map((file) => file.localPath).toSet();
      final rows = await txn.query(
        'media_attachments',
        columns: ['id', 'local_path', 'file_type'],
        where: 'entry_id = ? AND is_deleted = 0',
        whereArgs: [entry.id],
      );
      final removed = rows
          .where((row) => !keptPaths.contains(row['local_path']))
          .toList();
      if (entry.attachments.isNotEmpty || removed.isNotEmpty) {
        final batch = txn.batch();
        _upsertAttachments(batch, entry.id!, entry.attachments);
        final deletedAt = DateTime.now().toUtc().toIso8601String();
        for (final row in removed) {
          batch.update(
            'media_attachments',
            {
              'file_name': '',
              'display_name': null,
              'local_path': '',
              'mime_type': null,
              'file_size': null,
              'is_deleted': 1,
              'deleted_at': deletedAt,
            },
            where: 'id = ?',
            whereArgs: [row['id']],
          );
        }
        await batch.commit(noResult: true);
      }
      return removed;
    });
    for (final row in removed) {
      await const EntryPhotoStorage().removeAttachment(
        row['local_path'] as String,
        fileType: row['file_type'] as String,
      );
    }
  }

  @override
  Future<void> updateEntryFlags(int id, {bool? pinned, bool? favorite}) async {
    if (pinned == null && favorite == null) return;
    final db = await dbHelper.database;
    final updated = await db.update(
      'entries',
      {
        if (pinned != null) 'is_pinned': pinned ? 1 : 0,
        if (favorite != null) 'is_favorite': favorite ? 1 : 0,
      },
      where: 'id = ? AND is_deleted = 0 AND category_id IN (SELECT id FROM categories WHERE user_id = ?)',
      whereArgs: [id, await dbHelper.workspaceUserId()],
    );
    if (updated != 1) throw StateError('Entry not found.');
  }

  Future<void> _requireCategory(DatabaseExecutor db, int id, int userId) async {
    final rows = await db.query(
      'categories',
      columns: ['id'],
      where: 'id = ? AND user_id = ? AND is_deleted = 0',
      whereArgs: [id, userId],
    );
    if (rows.isEmpty) throw StateError('Category not found.');
  }

  // Convert an attachment row to the entity used by the editor and reader
  MediaAttachment _attachmentFromRow(Map<String, Object?> row) =>
      MediaAttachment(
        id: row['id'] as int,
        entryId: row['entry_id'] as int,
        fileType: row['file_type'] as String,
        fileName: row['file_name'] as String,
        displayName: row['display_name'] as String?,
        localPath: row['local_path'] as String,
        mimeType: row['mime_type'] as String?,
        fileSize: row['file_size'] as int?,
      );

  void _upsertAttachments(
    Batch batch,
    int entryId,
    List<MediaAttachment> attachments,
  ) {
    for (final attachment in attachments) {
      if (attachment.id == null) {
        // A previously saved draft may still have no attachment ID in memory.
        batch.rawInsert(
          '''INSERT INTO media_attachments
           (entry_id, file_type, file_name, local_path, mime_type, file_size, created_at, display_name)
           SELECT ?, ?, ?, ?, ?, ?, ?, ?
           WHERE NOT EXISTS (
             SELECT 1 FROM media_attachments WHERE entry_id = ? AND local_path = ?
           )''',
          [
            entryId,
            attachment.fileType,
            attachment.fileName,
            attachment.localPath,
            attachment.mimeType,
            attachment.fileSize,
            DateTime.now().toIso8601String(),
            attachment.displayName,
            entryId,
            attachment.localPath,
          ],
        );
      }
      // Update only metadata owned by this entry, never rename the physical file
      final label = attachment.displayName;
      batch.update(
        'media_attachments',
        {'display_name': label},
        where:
            'entry_id = ? AND local_path = ? AND '
            '${label == null ? 'display_name IS NOT NULL' : 'display_name IS NOT ?'}',
        whereArgs: [entryId, attachment.localPath, ?label],
      );
    }
  }

  @override
  Future<void> deleteEntry(int id) async {
    final db = await dbHelper.database;
    final userId = await dbHelper.workspaceUserId();
    final attachments = await db.transaction((txn) async {
      final owned = await txn.rawQuery(
        "SELECT entries.id FROM entries JOIN categories ON categories.id = entries.category_id WHERE entries.id = ? AND entries.is_deleted = 0 AND categories.user_id = ?",
        [id, userId],
      );
      if (owned.isEmpty) throw StateError("Entry not found.");
      final rows = await txn.query(
        'media_attachments',
        columns: ['local_path', 'file_type'],
        where: "entry_id = ? AND is_deleted = 0 AND file_type IN ('photo', 'audio', 'document', 'video')",
        whereArgs: [id],
      );
      final deletedAt = DateTime.now().toUtc().toIso8601String();
      await txn.delete(
        'media_attachments',
        where: 'entry_id = ?',
        whereArgs: [id],
      );
      await txn.update(
        'entries',
        {
          'title': '',
          'content': '',
          'private_content': '',
          'is_pinned': 0,
          'is_favorite': 0,
          'is_deleted': 1,
          'deleted_at': deletedAt,
          'updated_at': deletedAt,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      return rows;
    });

    // Clean up attachment copies only after the database transaction has committed
    for (final row in attachments) {
      final photoPath = row['local_path'] as String;
      final references = await db.query(
        'media_attachments',
        columns: ['id'],
        where: 'local_path = ?',
        whereArgs: [photoPath],
        limit: 1,
      );
      if (references.isEmpty) {
        await const EntryPhotoStorage().removeAttachment(
          photoPath,
          fileType: row['file_type'] as String,
        );
      }
    }
  }
}
