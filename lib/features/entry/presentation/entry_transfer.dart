import 'dart:async';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/security/private_content_store.dart';
import '../../../l10n/app_localizations.dart';
import '../../category/domain/entities/entry_category.dart';
import '../../category/domain/repositories/categories_repository.dart';
import '../../category/presentation/category_display_name.dart';
import '../../cloud_sync/presentation/guest_transfer_dialog.dart';
import '../data/datasources/entry_file_input.dart';
import '../data/datasources/entry_local_datasource.dart';
import '../data/datasources/entry_photo_storage.dart';
import '../data/entry_transfer_file.dart';
import '../domain/entities/entry.dart';
import '../domain/entities/media_attachment.dart';
import '../domain/repositories/entries_repository.dart';

import 'entry_file_inbox.dart';
import 'widgets/entry_formatted_content.dart';

enum _ExportAction { copy, share, save }

class EntryTransfer {
  static Future<void> export(BuildContext context, Entry entry) async {
    final l10n = AppLocalizations.of(context)!;
    final action = await _chooseExportAction(context, includeCopy: true);
    if (!context.mounted || action == null) return;

    if (action == _ExportAction.copy) {
      final text = [
        if (entry.title?.trim().isNotEmpty == true) entry.title!.trim(),
        entryClipboardText(entry.content),
      ].where((text) => text.isNotEmpty).join('\n\n');
      try {
        await Clipboard.setData(ClipboardData(text: text));
        if (context.mounted) _message(context, l10n.entryTextCopied);
      } catch (_) {
        if (context.mounted) _message(context, l10n.entryTransferFailed);
      }
      return;
    }

    final saved = await _run<bool>(context, l10n.exportEntryFile, (
      dialog,
    ) async {
      final prepared = await _prepareExport(dialog, [entry]);
      if (prepared == null || !dialog.mounted) return null;
      final item = prepared.single;
      return _deliver(
        dialog,
        action,
        EntryTransferFile.export(
          item.entry,
          privateContent: item.privateContent,
          privateEnvelope: item.privateEnvelope,
        ),
        EntryTransferFile.mimeType,
      );
    });
    if (saved == true && context.mounted) {
      _message(context, l10n.exportFileSaved);
    }
  }

  static Future<void> exportCategory(
    BuildContext context,
    EntryCategory category,
    List<EntryCategory> categories,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final repository = context.read<EntriesRepository>();
    final action = await _chooseExportAction(context, includeCopy: false);
    if (!context.mounted || action == null) return;
    final saved = await _run<bool>(context, l10n.exportCategory, (
      dialog,
    ) async {
      final children = <int, List<EntryCategory>>{};
      for (final item in categories) {
        final parentId = item.parentId;
        if (parentId != null) {
          children.putIfAbsent(parentId, () => []).add(item);
        }
      }
      final branch = [category];
      final ids = {category.id};
      for (var index = 0; index < branch.length; index++) {
        for (final child
            in children[branch[index].id] ?? const <EntryCategory>[]) {
          if (ids.add(child.id)) branch.add(child);
        }
      }
      final entries = (await repository.getEntries())
          .where((entry) => ids.contains(entry.categoryId) && !entry.isDeleted)
          .toList();
      if (!dialog.mounted) return null;
      final prepared = await _prepareExport(dialog, entries);
      if (prepared == null || !dialog.mounted) return null;
      return _deliver(
        dialog,
        action,
        EntryTransferFile.exportCategory(branch, prepared),
        'application/zip',
      );
    });
    if (saved == true && context.mounted) {
      _message(context, l10n.exportFileSaved);
    }
  }

  static Future<_ExportAction?> _chooseExportAction(
    BuildContext context, {
    required bool includeCopy,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final hint = includeCopy
        ? l10n.exportEntryFileHint
        : l10n.exportCategoryHint;
    return showModalBottomSheet<_ExportAction>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(hint, textAlign: TextAlign.center),
              ),
              if (includeCopy)
                ListTile(
                  leading: const Icon(Icons.copy_outlined),
                  title: Text(l10n.copyEntryText),
                  subtitle: Text(l10n.copyEntryTextHint),
                  onTap: () => Navigator.pop(sheet, _ExportAction.copy),
                ),
              if (!Platform.isLinux)
                ListTile(
                  leading: const Icon(Icons.ios_share),
                  title: Text(l10n.shareExportFile),
                  onTap: () => Navigator.pop(sheet, _ExportAction.share),
                ),
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: Text(l10n.saveExportFile),
                onTap: () => Navigator.pop(sheet, _ExportAction.save),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<List<PreparedEntryExport>?> _prepareExport(
    BuildContext context,
    List<Entry> entries,
  ) async {
    if (!entries.any((entry) => entry.privateContent.isNotEmpty)) {
      return [
        for (final entry in entries)
          (entry: entry, privateContent: '', privateEnvelope: null),
      ];
    }

    final l10n = AppLocalizations.of(context)!;
    final sourceKey = await _workspaceKey(context);
    if (sourceKey == null) return null;
    try {
      if (!context.mounted) return null;
      final access = await showEntryTransferPassword(
        context,
        title: l10n.entryFilePassword,
        description: l10n.entryFilePasswordHint,
        creating: true,
      );
      final password = access?.password;
      if (password == null || !context.mounted) return null;

      final key = await PrivateContentStore.cipher.newSecretKey();
      try {
        final envelope = await PrivateContentStore.createPasswordEnvelope(
          key,
          password,
        );
        final prepared = <PreparedEntryExport>[];
        for (final entry in entries) {
          var sealed = '';
          if (entry.privateContent.isNotEmpty) {
            final value = await PrivateContentStore.decrypt(
              entry.privateContent,
              sourceKey,
            );
            sealed = await PrivateContentStore.encrypt(value, key);
          }
          prepared.add((
            entry: entry,
            privateContent: sealed,
            privateEnvelope: sealed.isEmpty ? null : envelope,
          ));
        }
        return prepared;
      } finally {
        key.destroy();
      }
    } finally {
      sourceKey.destroy();
    }
  }

  static Future<bool> _deliver(
    BuildContext context,
    _ExportAction action,
    Future<File> export,
    String mimeType,
  ) async {
    final file = await export;
    var keepFile = false;
    try {
      if (!context.mounted) return false;
      if (action == _ExportAction.share) {
        final box = context.findRenderObject();
        final origin = box is RenderBox && box.hasSize
            ? box.localToGlobal(Offset.zero) & box.size
            : null;
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: mimeType)],
            sharePositionOrigin: origin,
          ),
        );
        // Desktop share targets can read the file after the picker returns.
        keepFile = Platform.isWindows || Platform.isMacOS;
        return false;
      }

      if (Platform.isAndroid || Platform.isIOS) {
        return await const MethodChannel('entries/entry_files')
                .invokeMethod<bool>('saveFile', {
                  'path': file.path,
                  'mimeType': mimeType,
                }) ??
            false;
      }
      final extension = p.extension(file.path).substring(1);
      final location = await getSaveLocation(
        suggestedName: p.basename(file.path),
        acceptedTypeGroups: [
          XTypeGroup(
            label: extension == 'zip' ? 'ZIP' : 'EntryNote',
            extensions: [extension],
          ),
        ],
      );
      if (location == null) return false;
      await file.copy(location.path);
      return true;
    } finally {
      if (!keepFile) await file.parent.delete(recursive: true);
    }
  }

  static Future<void> exportStructure(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final categoriesRepository = context.read<CategoriesRepository>();
    final entriesRepository = context.read<EntriesRepository>();
    final saved = await _run<bool>(context, l10n.exportGeneral, (dialog) async {
      String? destination;
      if (!Platform.isAndroid && !Platform.isIOS) {
        destination = (await getSaveLocation(
          suggestedName: EntryStructureFile.suggestedName,
          acceptedTypeGroups: const [
            XTypeGroup(label: 'ZIP', extensions: ['zip']),
          ],
        ))?.path;
        if (destination == null || !dialog.mounted) return false;
      }
      final categories = _orderedCategories(
        await categoriesRepository.getCategories(),
      );
      final entries = (await entriesRepository.getEntries())
          .where((entry) => !entry.isDeleted)
          .toList();
      if (!dialog.mounted) return false;
      final prepared = await _prepareExport(dialog, entries);
      if (prepared == null || !dialog.mounted) return false;
      if (destination != null) {
        await EntryStructureFile.export(
          categories,
          prepared,
          destination: destination,
        );
        return true;
      }
      if (Platform.isAndroid) {
        return _exportStructureOnAndroid(dialog, categories, prepared);
      }
      return _deliver(
        dialog,
        _ExportAction.save,
        EntryStructureFile.export(categories, prepared),
        'application/zip',
      );
    });
    if (saved == true && context.mounted) {
      _message(context, l10n.exportFileSaved);
    }
  }

  static Future<bool> _exportStructureOnAndroid(
    BuildContext context,
    List<EntryCategory> categories,
    List<PreparedEntryExport> entries,
  ) async {
    const channel = MethodChannel('entries/entry_files');
    final selected = await channel.invokeMapMethod<String, String?>(
      'chooseStructureDestination',
      {'name': EntryStructureFile.suggestedName},
    );
    if (selected == null) return false;
    File? temporary;
    var committed = false;
    try {
      if (!context.mounted) return false;
      final path = selected['path'];
      if (path != null) {
        await EntryStructureFile.writeDocument(path, categories, entries);
      } else {
        temporary = await EntryStructureFile.export(categories, entries);
      }
      committed =
          await channel.invokeMethod<bool>('finishStructureDestination', {
            'commit': true,
            if (temporary != null) 'from': temporary.path,
          }) ==
          true;
      if (!committed)
        throw const FileSystemException('Could not save structure export.');
      return true;
    } finally {
      if (!committed) {
        await channel.invokeMethod<bool>('finishStructureDestination', {
          'commit': false,
        });
      }
      await temporary?.parent.delete(recursive: true);
    }
  }

  static List<EntryCategory> _orderedCategories(
    List<EntryCategory> categories,
  ) {
    final children = <int?, List<EntryCategory>>{};
    for (final category in categories) {
      children.putIfAbsent(category.parentId, () => []).add(category);
    }
    final ordered = [...?children[null]];
    for (var index = 0; index < ordered.length; index++) {
      ordered.addAll(children[ordered[index].id] ?? const []);
    }
    if (ordered.length != categories.length)
      throw EntryTransferFailure.invalidCategory;
    return ordered;
  }

  static Future<int?> importCategory(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final data = EntryLocalDataSourceImpl(context.read<DatabaseHelper>());
    return _run<int>(context, l10n.importCategory, (dialog) async {
      final source = await _pickFile(isCategory: true);
      if (source == null) return null;
      ImportedCategoryFile? file;
      try {
        file = await EntryTransferFile.readCategory(source);
        final id = await EntryTransferFile.receiptId(source, file.transferId);
        if (!dialog.mounted) return null;
        final result = await _persistImport(
          dialog,
          data,
          id,
          file.categories,
          file.entries,
          title: l10n.importCategory,
          description: l10n.importCategoryConfirmation(
            l10n.categoryDisplayName(file.categories.first.name),
          ),
        );
        return result?.categoryId;
      } finally {
        await file?.dispose();
        await _discardPickedArchive(source);
      }
    });
  }

  static Future<bool> importStructure(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final data = EntryLocalDataSourceImpl(context.read<DatabaseHelper>());
    return await _run<bool>(context, l10n.importGeneral, (dialog) async {
          final source = await _pickFile(isCategory: true, isStructure: true);
          if (source == null) return false;
          try {
            final file = await EntryStructureFile.inspect(source);
            final id = await EntryTransferFile.receiptId(
              source,
              file.transferId,
            );
            if (!dialog.mounted) return false;
            final result = await _persistImport(
              dialog,
              data,
              id,
              file.categories,
              file.entries,
              title: l10n.importGeneral,
              description: l10n.generalImportDescription,
              stageStructure: (session) async {
                if (Platform.isAndroid || Platform.isIOS) {
                  final available = await const MethodChannel(
                    'entries/entry_files',
                  ).invokeMethod<int>('availableImportBytes');
                  if (available != null && file.attachmentBytes > available) {
                    throw EntryTransferFailure.notEnoughSpace;
                  }
                }
                return file.stageAttachments(source, session);
              },
            );
            return result != null;
          } finally {
            await _discardPickedArchive(source);
          }
        }) ??
        false;
  }

  static Future<Entry?> import(BuildContext context, {String? incoming}) {
    final l10n = AppLocalizations.of(context)!;
    final data = EntryLocalDataSourceImpl(context.read<DatabaseHelper>());
    return _run<Entry>(context, l10n.importEntry, (dialog) async {
      final source = incoming ?? await _pickFile(isCategory: false);
      if (source == null) return null;
      ImportedEntryFile? file;
      try {
        if (source.isEmpty) throw EntryTransferFailure.invalid;
        file = await EntryTransferFile.read(source);
        final id = await EntryTransferFile.receiptId(source, file.transferId);
        final category = await data.getDefaultCategory();
        if (!dialog.mounted) return null;
        final result = await _persistImport(
          dialog,
          data,
          id,
          const [],
          [(categoryIndex: null, entry: file)],
          title: l10n.importEntry,
          description: l10n.importEntryConfirmation(
            file.title.isEmpty ? l10n.untitled : file.title,
            file.attachments.length,
            l10n.categoryDisplayName(category.name),
          ),
        );
        return result?.lastEntry;
      } finally {
        await file?.dispose();
        if (incoming != null) {
          await EntryFileInbox.instance.discard(source);
        } else {
          await _discardPickedArchive(source);
        }
      }
    });
  }

  static Future<({int? categoryId, Entry? lastEntry})?> _persistImport(
    BuildContext context,
    EntryLocalDataSourceImpl data,
    String transferId,
    List<TransferCategory> categories,
    List<ImportedTransferEntry> entries, {
    required String title,
    required String description,
    Future<EntryStructureFile> Function(String session)? stageStructure,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    await data.discardInterruptedImports();
    final seen = await data.hasImported(transferId);
    if (!context.mounted) return null;
    var allowRepeat = false;
    if (seen) {
      allowRepeat = await _confirmRepeat(context);
      if (!allowRepeat || !context.mounted) return null;
    }

    final inbox = await data.importInbox();
    if (!context.mounted) return null;
    final toInbox = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(
              l10n.importIntoCategory(
                l10n.categoryDisplayName(inbox?.name ?? l10n.importInbox),
              ),
            ),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(l10n.importDirectly),
          ),
        ],
      ),
    );
    if (toInbox == null || !context.mounted) return null;

    SecretKey? sourceKey;
    SecretKey? targetKey;
    String? session;
    final copied = <MediaAttachment>[];
    var committed = false;
    try {
      final privateEntries = entries.where(
        (item) => item.entry.privateContent.isNotEmpty,
      );
      if (privateEntries.isNotEmpty) {
        final access = await showEntryTransferPassword(
          context,
          title: l10n.entryFilePassword,
          description: l10n.enterEntryFilePassword,
        );
        final password = access?.password;
        if (password == null || !context.mounted) return null;
        sourceKey = await PrivateContentStore.unlockPasswordEnvelope(
          privateEntries.first.entry.privateEnvelope!,
          password,
        );
        if (!context.mounted) return null;
        targetKey = await _workspaceKey(context);
        if (targetKey == null || !context.mounted) return null;
      }

      if (stageStructure != null) {
        session = EntryTransferFile.newTransferId();
        await data.beginStructureImport(session);
        entries = (await stageStructure(session)).entries;
      }
      final drafts = <({int? categoryIndex, Entry entry})>[];
      for (final item in entries) {
        final entry = item.entry;
        var privateContent = '';
        if (entry.privateContent.isNotEmpty) {
          final value = await PrivateContentStore.decrypt(
            entry.privateContent,
            sourceKey!,
          );
          privateContent = await PrivateContentStore.encrypt(value, targetKey!);
        }
        final attachments = session == null
            ? await _copyAttachments(entry, copied)
            : entry.attachments;
        drafts.add((
          categoryIndex: item.categoryIndex,
          entry: entry.toDraft(
            categoryId: item.categoryIndex ?? 0,
            privateContent: privateContent,
            attachments: attachments,
          ),
        ));
      }
      while (context.mounted) {
        final result = await data.importTransfer(
          transferId: transferId,
          categories: categories,
          entries: drafts,
          inboxName: toInbox ? l10n.importInbox : null,
          allowRepeat: allowRepeat,
          stagingSession: session,
        );
        if (result != null) {
          committed = true;
          return result;
        }
        if (!context.mounted || !await _confirmRepeat(context)) break;
        allowRepeat = true;
      }
      return null;
    } finally {
      sourceKey?.destroy();
      targetKey?.destroy();
      if (!committed) await _removeAttachments(copied);
      if (session != null) {
        await data.endStructureImport(session, committed: committed);
      }
    }
  }

  static Future<bool> _confirmRepeat(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final proceed = await _confirmImport(
      context,
      l10n.archiveAlreadyImported,
      l10n.archiveAlreadyImportedMessage,
      l10n.importAnyway,
    );
    if (!proceed || !context.mounted) return false;
    return _confirmImport(
      context,
      l10n.confirmRepeatImport,
      l10n.confirmRepeatImportMessage,
      l10n.importAnyway,
    );
  }

  static Future<String?> _pickFile({
    required bool isCategory,
    bool isStructure = false,
  }) async {
    final extension = isCategory ? 'zip' : EntryTransferFile.extension;
    if (Platform.isIOS) {
      return const MethodChannel('entries/entry_files')
          .invokeMethod<String>('pickImportFile', {'extension': extension});
    }
    if (Platform.isAndroid) {
      final selected = await const MethodChannel('entries/attachment_picker')
          .invokeListMethod<Map<Object?, Object?>>('pick', {
            'extensions': [extension],
            'mimeTypes': [
              if (!isCategory) EntryTransferFile.mimeType,
              'application/octet-stream',
              'application/zip',
              if (isCategory) 'application/x-zip-compressed',
            ],
            if (!isCategory)
              'maxBytes': EntryTransferFile.maxBytes + 8 * 1024 * 1024,
            if (isCategory) 'preferDirect': true,
            'multiple': false,
          });
      if (selected == null || selected.isEmpty) return null;
      if (selected.first['status'] == 'no_space') {
        throw EntryTransferFailure.notEnoughSpace;
      }
      if (selected.first['status'] == 'skipped') {
        throw isCategory
            ? EntryTransferFailure.categoryTooLarge
            : EntryTransferFailure.tooLarge;
      }
      final path = selected.first['path'] as String?;
      if (path == null) {
        if (isStructure) throw EntryTransferFailure.invalidStructure;
        throw isCategory
            ? EntryTransferFailure.invalidCategory
            : EntryTransferFailure.invalid;
      }
      return path;
    }
    return (await openFile(
      acceptedTypeGroups: [
        XTypeGroup(
          label: isCategory ? 'ZIP' : 'EntryNote',
          extensions: [extension],
          uniformTypeIdentifiers: [
            isCategory ? 'com.pkware.zip-archive' : 'app.entrynote.entry',
          ],
        ),
      ],
    ))?.path;
  }

  static Future<void> _discardPickedArchive(String source) async {
    if (Platform.isIOS) {
      await const MethodChannel('entries/entry_files')
          .invokeMethod<void>('releaseImportFile', {'path': source});
    } else if (Platform.isAndroid && source.startsWith('/proc/self/fd/')) {
      await const MethodChannel('entries/attachment_picker')
          .invokeMethod<void>('releaseDocument', {'path': source});
    } else {
      await EntryFileInput.discardPickedFile(source);
    }
  }

  static Future<bool> _confirmImport(
    BuildContext context,
    String title,
    String message,
    String action,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    return await showDialog<bool>(
          context: context,
          builder: (confirmation) => AlertDialog(
            scrollable: true,
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(confirmation, false),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(confirmation, true),
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }

  static Future<List<MediaAttachment>> _copyAttachments(
    ImportedEntryFile entry,
    List<MediaAttachment> staged,
  ) async {
    const storage = EntryPhotoStorage();
    final attachments = <MediaAttachment>[];
    for (final file in entry.attachments) {
      final attachment = (await storage.copyAttachment(
        file.localPath,
        file.fileName,
        fileType: file.fileType,
        preserveOriginal: true,
        moveOriginal: true,
      )).withDisplayName(file.displayName ?? '');
      staged.add(attachment);
      attachments.add(attachment);
    }
    return attachments;
  }

  static Future<void> _removeAttachments(List<MediaAttachment> staged) async {
    const storage = EntryPhotoStorage();
    for (final file in staged) {
      await storage.removeAttachment(file.localPath, fileType: file.fileType);
    }
  }

  static Future<SecretKey?> _workspaceKey(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    if (PrivateContentStore.supportsBiometrics &&
        !await PrivateContentStore.hasScreenLock()) {
      throw PrivateRecoveryFailure.noScreenLock;
    }
    final creating = !await PrivateContentStore.hasPassword();
    final allowDevice =
        !creating && await PrivateContentStore.hasDeviceRecovery();
    if (!context.mounted) return null;
    final access = await showEntryTransferPassword(
      context,
      title: creating ? l10n.createPassword : l10n.privateInformation,
      creating: creating,
      allowDevice: allowDevice,
    );
    if (access == null || !context.mounted) return null;
    final key = access.useDevice
        ? await PrivateContentStore.unlockWithDeviceRecovery(
            prompt: l10n.privateInformation,
          )
        : await PrivateContentStore.unlockWithPassword(
            access.password!,
            isExisting: !creating,
          );
    if (key != null) {
      try {
        await PrivateContentStore.prepareDeviceRecovery(key);
      } catch (_) {
        key.destroy();
        rethrow;
      }
    }
    return key;
  }

  static void _message(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  static Future<T?> _run<T>(
    BuildContext context,
    String title,
    Future<T?> Function(BuildContext) operation,
  ) => showDialog<T>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _TransferOperation<T>(title: title, operation: operation),
  );
}

class _TransferOperation<T> extends StatefulWidget {
  const _TransferOperation({required this.title, required this.operation});
  final String title;
  final Future<T?> Function(BuildContext) operation;
  @override
  State<_TransferOperation<T>> createState() => _TransferOperationState<T>();
}

class _TransferOperationState<T> extends State<_TransferOperation<T>> {
  String? _error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    try {
      final result = await widget.operation(context);
      if (mounted) Navigator.pop(context, result);
    } catch (error) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      setState(
        () => _error = switch (error) {
          EntryTransferFailure.invalid => l10n.invalidEntryFile,
          EntryTransferFailure.invalidCategory => l10n.invalidCategoryFile,
          EntryTransferFailure.tooLarge => l10n.entryFileTooLarge,
          EntryTransferFailure.categoryTooLarge => l10n.categoryFileTooLarge,
          EntryTransferFailure.invalidStructure => l10n.invalidStructureFile,
          EntryTransferFailure.structureMetadataTooLarge =>
            l10n.structureMetadataTooLarge,
          EntryTransferFailure.notEnoughSpace => l10n.notEnoughTransferSpace,
          FileSystemException(osError: OSError(errorCode: 28 || 112)) =>
            l10n.notEnoughTransferSpace,
          EntryTransferFailure.missingFile => l10n.entryAttachmentMissing,
          PrivateRecoveryFailure.noScreenLock =>
            l10n.screenLockSetupInstructions,
          PrivateRecoveryFailure.missingKey => l10n.screenLockNeedsPriorUnlock,
          FormatException(message: 'Incorrect private password.') =>
            l10n.incorrectPrivateMergePassword,
          _ => l10n.entryTransferFailed,
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _error != null,
    child: AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: _error == null
          ? Row(
              children: [
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(),
                ),
                const SizedBox(width: 16),
                Expanded(child: Text(AppLocalizations.of(context)!.pleaseWait)),
              ],
            )
          : Text(_error!),
      actions: _error == null
          ? null
          : [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.close),
              ),
            ],
    ),
  );
}
