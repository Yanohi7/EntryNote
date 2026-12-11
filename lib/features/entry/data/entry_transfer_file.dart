import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:archive/archive_io.dart';
import 'package:cryptography/dart.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../category/domain/entities/entry_category.dart';
import '../domain/entities/entry.dart';
import '../domain/entities/media_attachment.dart';
import 'datasources/entry_file_input.dart';
import 'datasources/entry_photo_storage.dart';

part 'entry_structure_file.dart';

enum EntryTransferFailure implements Exception {
  invalid,
  tooLarge,
  missingFile,
  invalidCategory,
  categoryTooLarge,
  invalidStructure,
  structureMetadataTooLarge,
  notEnoughSpace,
}

typedef PreparedEntryExport = ({
  Entry entry,
  String privateContent,
  String? privateEnvelope,
});

typedef TransferCategory = ({String name, int? parentIndex});
typedef ImportedTransferEntry = ({int? categoryIndex, ImportedEntryFile entry});

/// Portable entries and ZIP archives of category folders.
class EntryTransferFile {
  static const extension = 'entrynote';
  static const mimeType = 'application/vnd.entrynote.entry';
  static const maxBytes = 512 * 1024 * 1024;
  static const _manifestLimit = 8 * 1024 * 1024;
  static const _categoryNoteDataLimit = 64 * 1024 * 1024;
  static const _categoryManifest = 'entrynote-category.json';
  static const _categoryFormat = 'entrynote.category';
  static const _maxCategoryItems = 20000;

  static String newTransferId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static Future<String> receiptId(String source, String? transferId) async {
    if (transferId != null) return 'archive:$transferId';
    return Isolate.run(() async {
      final sink = const DartSha256().newHashSink();
      await for (final bytes in File(source).openRead()) {
        sink.add(bytes);
      }
      sink.close();
      return 'legacy:${base64Url.encode((await sink.hash()).bytes)}';
    });
  }

  static String? _transferId(Object? value) {
    if (value == null) return null;
    if (value is String && RegExp(r'^[0-9a-f]{32}$').hasMatch(value))
      return value;
    throw EntryTransferFailure.invalid;
  }

  static Future<File> export(
    Entry entry, {
    String privateContent = '',
    String? privateEnvelope,
  }) => _createExport('${_fileStem(entry.title)}.$extension', (destination) {
    _writeEntry(destination, (
      entry: entry,
      privateContent: privateContent,
      privateEnvelope: privateEnvelope,
    ));
  });

  static Future<File> exportCategory(
    List<EntryCategory> branch,
    List<PreparedEntryExport> entries,
  ) {
    if (branch.length + entries.length + 1 > _maxCategoryItems) {
      throw EntryTransferFailure.categoryTooLarge;
    }
    final name = _fileStem(branch.first.name);
    return _createExport('$name.zip', (destination) {
      final encoder = ZipFileEncoder()
        ..create(destination, level: ZipFileEncoder.store);
      final scratch = File(p.join(p.dirname(destination), 'entry.tmp'));
      try {
        final paths = <int, String>{};
        final indices = <int, int>{};
        final used = <String>{_categoryManifest};
        final categories = <Map<String, Object?>>[];
        final notes = <Map<String, Object?>>[];
        var noteDataBytes = 0;
        for (final (index, category) in branch.indexed) {
          final parent = paths[category.parentId];
          final folder = parent == null
              ? name
              : '$parent/${_fileStem(category.name)}';
          final path = _uniquePath(folder, '', used);
          paths[category.id] = path;
          categories.add({
            'name': category.name,
            'parent': indices[category.parentId],
            'path': '$path/',
          });
          indices[category.id] = index;
          encoder.addArchiveFile(ArchiveFile.directory('$path/'));
        }
        for (final prepared in entries) {
          final entry = prepared.entry;
          final stem = '${paths[entry.categoryId]!}/${_fileStem(entry.title)}';
          final path = _uniquePath(stem, '.$extension', used);
          noteDataBytes += _writeEntry(scratch.path, prepared);
          if (noteDataBytes > _categoryNoteDataLimit) {
            throw EntryTransferFailure.categoryTooLarge;
          }
          encoder.addFileSync(scratch, path);
          scratch.deleteSync();
          notes.add({'category': indices[entry.categoryId], 'path': path});
        }
        final manifest = utf8.encode(
          jsonEncode({
            'format': _categoryFormat,
            'version': 1,
            'transferId': newTransferId(),
            'categories': categories,
            'entries': notes,
          }),
        );
        if (manifest.length > _manifestLimit) {
          throw EntryTransferFailure.categoryTooLarge;
        }
        encoder.addArchiveFile(
          ArchiveFile.noCompress(_categoryManifest, manifest.length, manifest),
        );
      } finally {
        encoder.closeSync();
      }
    });
  }

  static Future<ImportedCategoryFile> readCategory(String source) async {
    final directory = await (await getTemporaryDirectory()).createTemp(
      'entrynote-category-import-',
    );
    try {
      final result = await Isolate.run(
        () => _readCategory(source, directory.path),
      );
      return ImportedCategoryFile(
        directory,
        result.categories,
        result.entries,
        result.transferId,
      );
    } catch (error) {
      await directory.delete(recursive: true);
      if (error is FileSystemException ||
          error == EntryTransferFailure.categoryTooLarge ||
          error == EntryTransferFailure.tooLarge) {
        rethrow;
      }
      throw EntryTransferFailure.invalidCategory;
    }
  }

  static ({
    List<TransferCategory> categories,
    List<({int categoryIndex, ImportedEntryFile entry})> entries,
    String? transferId,
  })
  _readCategory(String source, String destination) {
    final sourceSize = File(source).lengthSync();
    final input = InputFileStream(source);
    Archive? archive;
    try {
      final headers = <String, int>{};
      var total = 0;
      for (final header in ZipDirectory().headers(
        input,
        files: false,
        verify: true,
      )) {
        final name = header.filename;
        final folder = name.endsWith('/');
        final mode = (header.externalFileAttributes >> 16) & 0xf000;
        if (headers.containsKey(name) ||
            !_validArchivePath(name, folder) ||
            (mode != 0 && mode != (folder ? 0x4000 : 0x8000)) ||
            (header.generalPurposeBitFlag & 1) != 0 ||
            header.compressionMethod != 0 ||
            header.compressedSize != header.uncompressedSize ||
            header.uncompressedSize < 0 ||
            (folder && header.uncompressedSize != 0) ||
            (name == _categoryManifest &&
                header.uncompressedSize > _manifestLimit) ||
            (!folder &&
                name != _categoryManifest &&
                !name.endsWith('.$extension'))) {
          throw EntryTransferFailure.invalidCategory;
        }
        headers[name] = header.uncompressedSize;
        total += header.uncompressedSize;
        if (total > sourceSize) throw EntryTransferFailure.invalidCategory;
        if (headers.length > _maxCategoryItems) {
          throw EntryTransferFailure.categoryTooLarge;
        }
      }
      if (!headers.containsKey(_categoryManifest)) {
        throw EntryTransferFailure.invalidCategory;
      }
      archive = ZipDecoder().decodeStream(input, verify: true);
      if (archive.length != headers.length ||
          archive.files.any(
            (file) =>
                file.isSymbolicLink ||
                file.compression != CompressionType.none ||
                file.size != headers[file.name] ||
                file.isFile == file.name.endsWith('/'),
          )) {
        throw EntryTransferFailure.invalidCategory;
      }
      final manifest = archive.findFile(_categoryManifest)!;
      final document = jsonDecode(utf8.decode(manifest.readBytes()!));
      if (document is! Map<String, dynamic> ||
          document['format'] != _categoryFormat ||
          document['version'] != 1 ||
          document['categories'] is! List ||
          document['entries'] is! List) {
        throw EntryTransferFailure.invalidCategory;
      }
      final folders = document['categories'] as List;
      final notes = document['entries'] as List;
      if (folders.isEmpty ||
          folders.length + notes.length + 1 != headers.length) {
        throw EntryTransferFailure.invalidCategory;
      }
      final categories = <TransferCategory>[];
      final paths = <String>[];
      final siblings = <(int?, String)>{};
      final used = <String>{_categoryManifest};
      for (final (index, folder) in folders.indexed) {
        if (folder is! Map<String, dynamic>) {
          throw EntryTransferFailure.invalidCategory;
        }
        final name = folder['name'];
        final parent = folder['parent'];
        final path = folder['path'];
        if (name is! String ||
            name.trim().isEmpty ||
            name.contains('\u0000') ||
            path is! String ||
            !path.endsWith('/') ||
            !headers.containsKey(path) ||
            !used.add(path) ||
            (index == 0
                ? parent != null
                : parent is! int || parent < 0 || parent >= index) ||
            !siblings.add((parent as int?, name))) {
          throw EntryTransferFailure.invalidCategory;
        }
        final parentIndex = parent;
        final parentPath = parentIndex == null ? '' : paths[parentIndex];
        if (!_directChild(path.substring(0, path.length - 1), parentPath)) {
          throw EntryTransferFailure.invalidCategory;
        }
        categories.add((name: name, parentIndex: parentIndex));
        paths.add(path);
      }
      final entries = <({int categoryIndex, ImportedEntryFile entry})>[];
      String? privateEnvelope;
      var noteDataBytes = 0;
      final scratch = File(p.join(destination, 'entry.tmp'));
      for (final (index, note) in notes.indexed) {
        if (note is! Map<String, dynamic>) {
          throw EntryTransferFailure.invalidCategory;
        }
        final category = note['category'];
        final path = note['path'];
        if (category is! int ||
            category < 0 ||
            category >= paths.length ||
            path is! String ||
            !path.endsWith('.$extension') ||
            !headers.containsKey(path) ||
            !used.add(path) ||
            !_directChild(path, paths[category])) {
          throw EntryTransferFailure.invalidCategory;
        }
        final file = archive.findFile(path);
        if (file == null ||
            !file.isFile ||
            file.size > maxBytes + _manifestLimit) {
          throw EntryTransferFailure.invalidCategory;
        }
        final output = OutputFileStream(scratch.path);
        try {
          file.writeContent(output);
        } finally {
          output.closeSync();
        }
        if (scratch.lengthSync() != file.size) {
          throw EntryTransferFailure.invalidCategory;
        }
        final folder = Directory(p.join(destination, '$index'))..createSync();
        final data = _read(
          scratch.path,
          folder.path,
          consumeManifest: (bytes) {
            noteDataBytes += bytes;
            if (noteDataBytes > _categoryNoteDataLimit) {
              throw EntryTransferFailure.categoryTooLarge;
            }
          },
        );
        scratch.deleteSync();
        final entry = ImportedEntryFile(folder, data);
        if (entry.privateContent.isNotEmpty) {
          privateEnvelope ??= entry.privateEnvelope;
          if (privateEnvelope != entry.privateEnvelope) {
            throw EntryTransferFailure.invalidCategory;
          }
        }
        entries.add((categoryIndex: category, entry: entry));
      }
      return (
        categories: categories,
        entries: entries,
        transferId: _transferId(document['transferId']),
      );
    } finally {
      archive?.clearSync();
      input.closeSync();
    }
  }

  static bool _validArchivePath(String path, bool folder) {
    if (path.contains(RegExp(r'[\x00-\x1f\\:<>"|?*]'))) return false;
    final name = folder ? path.substring(0, path.length - 1) : path;
    return name
        .split('/')
        .every((part) => part.isNotEmpty && part != '.' && part != '..');
  }

  static bool _directChild(String path, String parent) =>
      path.startsWith(parent) && !path.substring(parent.length).contains('/');

  static String _fileStem(String? value) {
    final sanitized = (value ?? '')
        .replaceAll(RegExp(r'[\x00-\x1f<>:"/\\|?*]'), '_')
        .trim();
    final name = String.fromCharCodes(sanitized.runes.take(55))
        .replaceFirst(RegExp(r'[ .]+$'), '');
    if (name.isEmpty) return 'EntryNote';
    final reserved = RegExp(
      r'^(con|prn|aux|nul|com[1-9¹²³]|lpt[1-9¹²³])(?:\.|$)',
      caseSensitive: false,
    );
    return reserved.hasMatch(name) ? '_$name' : name;
  }

  static String _uniquePath(String stem, String extension, Set<String> used) {
    var path = '$stem$extension';
    for (var suffix = 2; !used.add(path.toLowerCase()); suffix++) {
      path = '$stem ($suffix)$extension';
    }
    return path;
  }

  static Future<File> _createExport(
    String name,
    void Function(String) write,
  ) async {
    final directory = await (await getTemporaryDirectory()).createTemp(
      'entrynote-export-',
    );
    final destination = p.join(directory.path, name);
    try {
      await Isolate.run(() => write(destination));
      return File(destination);
    } catch (_) {
      await directory.delete(recursive: true);
      rethrow;
    }
  }

  static int _writeEntry(String destination, PreparedEntryExport prepared) {
    final document = _entryDocument(prepared, 'attachments');
    final sources = prepared.entry.attachments
        .map((file) => file.localPath)
        .toList();
    return _write(destination, document, sources);
  }

  static Map<String, Object?> _entryDocument(
    PreparedEntryExport prepared,
    String attachmentPrefix,
  ) {
    final (:entry, :privateContent, :privateEnvelope) = prepared;
    return <String, Object?>{
      'format': 'entrynote.entry',
      'version': 1,
      'transferId': newTransferId(),
      'title': entry.title ?? '',
      'content': entry.content,
      'createdAt': entry.createdAt.toUtc().toIso8601String(),
      'updatedAt': entry.updatedAt.toUtc().toIso8601String(),
      'isPinned': entry.isPinned,
      'isFavorite': entry.isFavorite,
      if (privateContent.isNotEmpty) ...{
        'privateContent': privateContent,
        'privateEnvelope': privateEnvelope,
      },
      'attachments': [
        for (final (index, file) in entry.attachments.indexed)
          {
            'path': '$attachmentPrefix/$index',
            'type': file.fileType,
            'name': file.fileName,
            'label': file.displayName,
            'mimeType': file.mimeType,
          },
      ],
    };
  }

  static int _write(
    String destination,
    Map<String, Object?> document,
    List<String> sources,
  ) {
    final manifest = utf8.encode(jsonEncode(document));
    var total = manifest.length;
    if (manifest.length > _manifestLimit || sources.length > 512) {
      throw EntryTransferFailure.tooLarge;
    }
    for (final source in sources) {
      final file = File(source);
      if (!file.existsSync()) throw EntryTransferFailure.missingFile;
      total += file.lengthSync();
      if (total > maxBytes) throw EntryTransferFailure.tooLarge;
    }
    final encoder = ZipFileEncoder()
      ..create(destination, level: ZipFileEncoder.store);
    try {
      encoder.addArchiveFile(
        ArchiveFile.noCompress('entry.json', manifest.length, manifest),
      );
      for (final (index, source) in sources.indexed) {
        encoder.addFileSync(File(source), 'attachments/$index');
      }
    } finally {
      encoder.closeSync();
    }
    return manifest.length;
  }

  static Future<ImportedEntryFile> read(String source) async {
    final directory = await (await getTemporaryDirectory()).createTemp(
      'entrynote-import-',
    );
    try {
      final root = directory.path;
      final data = await Isolate.run(() => _read(source, root));
      return ImportedEntryFile(directory, data);
    } catch (error) {
      await directory.delete(recursive: true);
      if (error is EntryTransferFailure || error is FileSystemException)
        rethrow;
      throw EntryTransferFailure.invalid;
    }
  }

  static Map<String, dynamic> _read(
    String source,
    String destination, {
    void Function(int)? consumeManifest,
  }) {
    final requireStored = consumeManifest != null;
    if (File(source).lengthSync() > maxBytes + _manifestLimit) {
      throw EntryTransferFailure.tooLarge;
    }
    final stream = InputFileStream(source);
    Archive? archive;
    try {
      final names = <String>{};
      var expectedBytes = 0;
      // Check sizes and file kinds before the decoder can inspect link contents.
      for (final header in ZipDirectory().headers(
        stream,
        files: false,
        verify: true,
      )) {
        final mode = (header.externalFileAttributes >> 16) & 0xf000;
        if (!names.add(header.filename) ||
            names.length > 513 ||
            (header.filename != 'entry.json' &&
                !RegExp(r'^attachments/[0-9]+$').hasMatch(header.filename)) ||
            (mode != 0 && mode != 0x8000) ||
            (header.generalPurposeBitFlag & 1) != 0 ||
            (requireStored &&
                (header.compressionMethod != 0 ||
                    header.compressedSize != header.uncompressedSize)) ||
            header.uncompressedSize < 0 ||
            (header.filename == 'entry.json' &&
                header.uncompressedSize > _manifestLimit)) {
          throw EntryTransferFailure.invalid;
        }
        expectedBytes += header.uncompressedSize;
        if (expectedBytes > maxBytes) throw EntryTransferFailure.tooLarge;
      }
      final decoder = ZipDecoder();
      archive = decoder.decodeStream(stream, verify: true);
      if (archive.length > 513 ||
          decoder.directory.fileHeaders.length != archive.length) {
        throw EntryTransferFailure.invalid;
      }
      var total = 0;
      for (final file in archive) {
        if (!file.isFile ||
            file.isSymbolicLink ||
            (requireStored && file.compression != CompressionType.none) ||
            file.size < 0 ||
            (file.name != 'entry.json' &&
                !RegExp(r'^attachments/[0-9]+$').hasMatch(file.name))) {
          throw EntryTransferFailure.invalid;
        }
        total += file.size;
        if (total > maxBytes) throw EntryTransferFailure.tooLarge;
      }
      final manifest = archive.findFile('entry.json');
      if (manifest == null || manifest.size > _manifestLimit) {
        throw EntryTransferFailure.invalid;
      }
      consumeManifest?.call(manifest.size);
      final data = _parseEntry(manifest.readBytes()!);
      final used = <String>{'entry.json'};
      for (final item in data['attachments'] as List) {
        _requireAttachment(item);
        if (!used.add(item['path'] as String))
          throw EntryTransferFailure.invalid;
        final file = archive.findFile(item['path'] as String);
        if (file == null || !file.name.startsWith('attachments/')) {
          throw EntryTransferFailure.invalid;
        }
        if (requireStored &&
            !_validAttachment(
              item['type'] as String,
              item['name'] as String,
              file.size,
            )) {
          throw EntryTransferFailure.invalid;
        }
        // Use our own filename instead of extracting an archive-controlled path.
        final outputPath = p.join(destination, '${used.length}');
        final output = OutputFileStream(outputPath);
        try {
          file.writeContent(output);
        } finally {
          output.closeSync();
        }
        if (File(outputPath).lengthSync() != file.size) {
          throw EntryTransferFailure.invalid;
        }
        item['localPath'] = outputPath;
        item['size'] = file.size;
      }
      if (used.length != archive.length) throw EntryTransferFailure.invalid;
      return data;
    } finally {
      archive?.clearSync();
      stream.closeSync();
    }
  }

  static Map<String, dynamic> _parseEntry(List<int> bytes) =>
      _validateEntry(jsonDecode(utf8.decode(bytes)));

  static Map<String, dynamic> _validateEntry(Object? data) {
    if (data is! Map<String, dynamic> ||
        data['format'] != 'entrynote.entry' ||
        data['version'] != 1 ||
        data['title'] is! String ||
        data['content'] is! String ||
        data['attachments'] is! List ||
        data['isPinned'] is! bool ||
        data['isFavorite'] is! bool ||
        DateTime.tryParse('${data['createdAt']}') == null ||
        DateTime.tryParse('${data['updatedAt']}') == null ||
        (data['privateContent'] != null && data['privateContent'] is! String) ||
        (data['privateContent'] is String &&
            (data['privateContent'] as String).isNotEmpty &&
            (data['privateEnvelope'] is! String ||
                (data['privateEnvelope'] as String).length > 16384 ||
                (data['privateContent'] as String).length > 65536))) {
      throw EntryTransferFailure.invalid;
    }
    _transferId(data['transferId']);
    return data;
  }

  static void _requireAttachment(Object? item) {
    if (item is! Map<String, dynamic> ||
        item['path'] is! String ||
        item['name'] is! String ||
        (item['name'] as String).isEmpty ||
        (item['name'] as String).length > 512 ||
        RegExp(r'[\x00-\x1f/\\]').hasMatch(item['name'] as String) ||
        !const ['photo', 'audio', 'video', 'document'].contains(item['type']) ||
        (item['label'] != null && item['label'] is! String) ||
        (item['mimeType'] != null && item['mimeType'] is! String)) {
      throw EntryTransferFailure.invalid;
    }
  }

  static bool _validAttachment(String type, String name, int length) {
    final ext = p.extension(name).toLowerCase().replaceFirst('.', '');
    return switch (type) {
      'photo' => const [
        'jpg',
        'jpeg',
        'png',
        'webp',
        'gif',
        'bmp',
        'heic',
        'heif',
        'avif',
        'tif',
        'tiff',
      ].contains(ext),
      'audio' => const [
        'm4a',
        'aac',
        'mp3',
        'wav',
        'ogg',
        'opus',
        'flac',
        'amr',
        'caf',
        '3gp',
      ].contains(ext),
      'video' =>
        length <= EntryFileInput.maxBytes &&
            EntryFileInput.videoExtensions.contains(ext),
      'document' =>
        length <= EntryFileInput.maxBytes &&
            EntryFileInput.extensions.contains(ext) &&
            !EntryFileInput.videoExtensions.contains(ext),
      _ => false,
    };
  }
}

class ImportedCategoryFile {
  const ImportedCategoryFile(
    this.directory,
    this.categories,
    this.entries,
    this.transferId,
  );
  final Directory directory;
  final String? transferId;
  final List<TransferCategory> categories;
  final List<({int categoryIndex, ImportedEntryFile entry})> entries;
  Future<void> dispose() => directory.delete(recursive: true);
}

class ImportedEntryFile {
  ImportedEntryFile(this.directory, this.data);
  ImportedEntryFile.metadata(this.data) : directory = null;
  final Directory? directory;
  final Map<String, dynamic> data;
  String? get transferId => EntryTransferFile._transferId(data['transferId']);
  String get title => data['title'] as String;
  String get content => data['content'] as String;
  bool get isPinned => data['isPinned'] as bool;
  bool get isFavorite => data['isFavorite'] as bool;
  String get privateContent => data['privateContent'] as String? ?? '';
  String? get privateEnvelope => data['privateEnvelope'] as String?;
  DateTime get createdAt => DateTime.parse(data['createdAt'] as String);
  DateTime get updatedAt => DateTime.parse(data['updatedAt'] as String);
  List<MediaAttachment> get attachments => [
    for (final item in data['attachments'] as List)
      MediaAttachment(
        fileType: item['type'] as String,
        fileName: item['name'] as String,
        displayName: item['label'] as String?,
        mimeType: item['mimeType'] as String?,
        localPath: item['localPath'] as String,
        fileSize: item['size'] as int,
      ),
  ];
  Entry toDraft({
    required int categoryId,
    String categoryName = 'General',
    required String privateContent,
    required List<MediaAttachment> attachments,
  }) => Entry(
    categoryId: categoryId,
    categoryName: categoryName,
    title: title,
    content: content,
    privateContent: privateContent,
    createdAt: createdAt,
    updatedAt: updatedAt,
    isPinned: isPinned,
    isFavorite: isFavorite,
    attachments: attachments,
  );
  Future<void> dispose() async => directory?.delete(recursive: true);
}
