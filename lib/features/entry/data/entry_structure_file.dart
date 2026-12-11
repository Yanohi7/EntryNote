part of 'entry_transfer_file.dart';

/// A full workspace archive stores attachments once, directly as ZIP members.
class EntryStructureFile {
  static const suggestedName = 'EntryNote.zip';
  static const _manifest = 'entrynote-structure.json';
  static const _format = 'entrynote.structure';
  static const _manifestLimit = 64 * 1024 * 1024;

  const EntryStructureFile._(
    this.transferId,
    this.categories,
    this.entries,
    this._json,
  );

  final String transferId;
  final List<TransferCategory> categories;
  final List<ImportedTransferEntry> entries;
  final String _json;

  int get attachmentBytes => entries.fold(
    0,
    (total, item) =>
        total +
        (item.entry.data['attachments'] as List).fold<int>(
          0,
          (sum, file) => sum + (file['size'] as int),
        ),
  );

  static Future<File> export(
    List<EntryCategory> categories,
    List<PreparedEntryExport> entries, {
    String? destination,
  }) async {
    if (destination == null) {
      return EntryTransferFile._createExport(
        suggestedName,
        (path) => _write(path, categories, entries),
      );
    }
    final partial = '$destination.${EntryTransferFile.newTransferId()}.partial';
    try {
      await Isolate.run(() => _write(partial, categories, entries));
      return await File(partial).rename(destination);
    } finally {
      final file = File(partial);
      if (await file.exists()) await file.delete();
    }
  }

  /// The native picker owns this newly created document until the write completes.
  static Future<void> writeDocument(
    String path,
    List<EntryCategory> categories,
    List<PreparedEntryExport> entries,
  ) => Isolate.run(() => _write(path, categories, entries));

  static void _write(
    String destination,
    List<EntryCategory> categories,
    List<PreparedEntryExport> entries,
  ) {
    final indices = <int, int>{};
    final folders = <Map<String, Object?>>[];
    for (final (index, category) in categories.indexed) {
      final parent = category.parentId;
      if (parent != null && !indices.containsKey(parent)) {
        throw EntryTransferFailure.invalidCategory;
      }
      folders.add({'name': category.name, 'parent': indices[parent]});
      indices[category.id] = index;
    }
    final notes = <Map<String, Object?>>[];
    for (final (index, prepared) in entries.indexed) {
      final categoryIndex = indices[prepared.entry.categoryId];
      if (categoryIndex == null) throw EntryTransferFailure.invalidCategory;
      notes.add({
        'category': categoryIndex,
        'entry': EntryTransferFile._entryDocument(
          prepared,
          _attachmentPrefix(index),
        ),
      });
    }
    final manifest = utf8.encode(
      jsonEncode({
        'format': _format,
        'version': 1,
        'transferId': EntryTransferFile.newTransferId(),
        'categories': folders,
        'notes': notes,
      }),
    );
    if (manifest.length > _manifestLimit)
      throw EntryTransferFailure.structureMetadataTooLarge;

    final encoder = ZipFileEncoder()
      ..create(destination, level: ZipFileEncoder.store);
    try {
      encoder.addArchiveFile(
        ArchiveFile.noCompress(_manifest, manifest.length, manifest),
      );
      for (final (index, prepared) in entries.indexed) {
        for (final (number, attachment) in prepared.entry.attachments.indexed) {
          final source = File(attachment.localPath);
          if (!source.existsSync()) throw EntryTransferFailure.missingFile;
          if (!EntryTransferFile._validAttachment(
            attachment.fileType,
            attachment.fileName,
            source.lengthSync(),
          )) {
            throw EntryTransferFailure.invalidStructure;
          }
          encoder.addFileSync(source, '${_attachmentPrefix(index)}/$number');
        }
      }
    } finally {
      encoder.closeSync();
    }
  }

  static Future<EntryStructureFile> inspect(String source) =>
      Isolate.run(() => _withArchive(source, (archive) => _parse(archive)));

  Future<EntryStructureFile> stageAttachments(
    String source,
    String session,
  ) async {
    final support = (await getApplicationSupportDirectory()).path;
    final expected = _json;
    return Isolate.run(
      () => _withArchive(source, (archive) {
        final package = _parse(archive);
        if (package._json != expected)
          throw EntryTransferFailure.invalidStructure;
        for (final (entryIndex, note) in package.entries.indexed) {
          for (final (index, item)
              in (note.entry.data['attachments'] as List).indexed) {
            final member = archive.findFile(item['path'] as String)!;
            final folder = structureAttachmentFolder(
              support,
              item['type'] as String,
              session,
            )..createSync(recursive: true);
            final extension = p.extension(item['name'] as String).toLowerCase();
            final path = p.join(
              folder.path,
              'attachment_${entryIndex}_$index$extension',
            );
            final output = OutputFileStream(path);
            try {
              member.writeContent(output);
            } finally {
              output.closeSync();
            }
            if (File(path).lengthSync() != member.size)
              throw EntryTransferFailure.invalidStructure;
            item['localPath'] = path;
          }
        }
        return package;
      }),
    );
  }

  static T _withArchive<T>(String source, T Function(Archive) read) {
    final sourceSize = File(source).lengthSync();
    final input = InputFileStream(source);
    Archive? archive;
    try {
      final sizes = <String, int>{};
      var total = 0;
      for (final header in ZipDirectory().headers(
        input,
        files: false,
        verify: true,
      )) {
        final name = header.filename;
        final mode = (header.externalFileAttributes >> 16) & 0xf000;
        final size = header.uncompressedSize;
        if (sizes.containsKey(name) ||
            (mode != 0 && mode != 0x8000) ||
            (header.generalPurposeBitFlag & 1) != 0 ||
            header.compressionMethod != 0 ||
            header.compressedSize != size ||
            size < 0 ||
            (name == _manifest && size > _manifestLimit) ||
            (name != _manifest && !RegExp(r'^files/\d+/\d+$').hasMatch(name))) {
          throw EntryTransferFailure.invalidStructure;
        }
        sizes[name] = size;
        total += size;
        if (total > sourceSize) throw EntryTransferFailure.invalidStructure;
      }
      if (!sizes.containsKey(_manifest))
        throw EntryTransferFailure.invalidStructure;
      archive = ZipDecoder().decodeStream(input, verify: true);
      if (archive.length != sizes.length ||
          archive.files.any(
            (member) =>
                !member.isFile ||
                member.isSymbolicLink ||
                member.compression != CompressionType.none ||
                member.size != sizes[member.name],
          )) {
        throw EntryTransferFailure.invalidStructure;
      }
      return read(archive);
    } on FileSystemException {
      rethrow;
    } catch (_) {
      throw EntryTransferFailure.invalidStructure;
    } finally {
      archive?.clearSync();
      input.closeSync();
    }
  }

  static EntryStructureFile _parse(Archive archive) {
    final json = utf8.decode(archive.findFile(_manifest)!.readBytes()!);
    final data = jsonDecode(json);
    if (data is! Map<String, dynamic> ||
        data['format'] != _format ||
        data['version'] != 1 ||
        data['categories'] is! List ||
        data['notes'] is! List) {
      throw EntryTransferFailure.invalidStructure;
    }
    final id = EntryTransferFile._transferId(data['transferId']);
    if (id == null) throw EntryTransferFailure.invalidStructure;
    final folders = <TransferCategory>[];
    final siblings = <(int?, String)>{};
    for (final folder in data['categories'] as List) {
      if (folder is! Map<String, dynamic>)
        throw EntryTransferFailure.invalidStructure;
      final name = folder['name'];
      final parent = folder['parent'];
      if (name is! String ||
          name.trim().isEmpty ||
          name.contains('\u0000') ||
          (parent != null &&
              (parent is! int || parent < 0 || parent >= folders.length)) ||
          !siblings.add((parent as int?, name))) {
        throw EntryTransferFailure.invalidStructure;
      }
      folders.add((name: name, parentIndex: parent));
    }

    final notes = <ImportedTransferEntry>[];
    final used = <String>{_manifest};
    String? envelope;
    for (final (index, note) in (data['notes'] as List).indexed) {
      if (note is! Map<String, dynamic>)
        throw EntryTransferFailure.invalidStructure;
      final category = note['category'];
      if (category is! int || category < 0 || category >= folders.length) {
        throw EntryTransferFailure.invalidStructure;
      }
      final entryData = EntryTransferFile._validateEntry(note['entry']);
      final entry = ImportedEntryFile.metadata(entryData);
      if (entry.privateContent.isNotEmpty) {
        envelope ??= entry.privateEnvelope;
        if (envelope != entry.privateEnvelope)
          throw EntryTransferFailure.invalidStructure;
      }
      for (final (number, item) in (entryData['attachments'] as List).indexed) {
        EntryTransferFile._requireAttachment(item);
        final path = '${_attachmentPrefix(index)}/$number';
        final file = archive.findFile(path);
        if (item['path'] != path ||
            file == null ||
            !used.add(path) ||
            !EntryTransferFile._validAttachment(
              item['type'] as String,
              item['name'] as String,
              file.size,
            )) {
          throw EntryTransferFailure.invalidStructure;
        }
        item['size'] = file.size;
      }
      notes.add((categoryIndex: category, entry: entry));
    }
    if (used.length != archive.length)
      throw EntryTransferFailure.invalidStructure;
    return EntryStructureFile._(id, folders, notes, json);
  }

  static String _attachmentPrefix(int index) => 'files/$index';
}
