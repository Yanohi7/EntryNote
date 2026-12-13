import 'dart:io';

import 'package:entrynote/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_video_thumbnail_plus/flutter_video_thumbnail_plus.dart';

import '../../data/datasources/entry_file_input.dart';
import '../../domain/entities/media_attachment.dart';
import '../entry_playback.dart';

class EntryFileList extends StatefulWidget {
  const EntryFileList({
    super.key,
    required this.files,
    this.onRemove,
    this.isEnabled = true,
    this.inFeed = false,
  });
  final List<MediaAttachment> files;
  final ValueChanged<MediaAttachment>? onRemove;
  final bool isEnabled, inFeed;
  @override
  State<EntryFileList> createState() => _EntryFileListState();
}

class _EntryFileListState extends State<EntryFileList> {
  bool _isOpening = false;
  Future<void> _open(MediaAttachment file) async {
    if (_isOpening || !widget.isEnabled) return;
    setState(() => _isOpening = true);
    try {
      if (file.fileType.toLowerCase() == 'video') {
        await context.read<EntryPlayback?>()?.pause();
        if (!mounted) return;
      }
      await EntryFileInput.open(file.localPath);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!
                  .couldNotOpenThisFileItMayNoLongerBeAvailable,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isOpening = false);
    }
  }

  IconData _icon(String name) => switch (name.split('.').last.toLowerCase()) {
    'pdf' => Icons.picture_as_pdf_outlined,
    'xls' || 'xlsx' || 'csv' || 'ods' => Icons.table_chart_outlined,
    'doc' || 'docx' || 'txt' || 'rtf' || 'odt' => Icons.description_outlined,
    'zip' || '7z' || 'rar' || 'tar' || 'gz' => Icons.folder_zip_outlined,
    'ppt' || 'pptx' => Icons.slideshow_outlined,
    _ => Icons.insert_drive_file_outlined,
  };

  @override
  Widget build(BuildContext context) =>
      Column(children: [for (final file in widget.files) _tile(context, file)]);

  Widget _tile(BuildContext context, MediaAttachment file) {
    final video = file.fileType.toLowerCase() == 'video';
    final wide = widget.inFeed && video;
    final enabled = widget.isEnabled && !_isOpening;
    final l = AppLocalizations.of(context)!;
    return Padding(
      key: ValueKey(file.localPath),
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? () => _open(file) : null,
          child: Column(
            children: [
              if (wide)
                Tooltip(
                  message: l.playVideo,
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: _VideoPreview(path: file.localPath, wide: true),
                  ),
                ),
              ListTile(
                leading: wide
                    ? null
                    : video
                    ? _VideoPreview(path: file.localPath)
                    : Icon(_icon(file.fileName)),
                title: Text(
                  file.fileName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: _FileSubtitle(file),
                trailing: widget.onRemove == null
                    ? const Icon(Icons.open_in_new, size: 18)
                    : IconButton(
                        tooltip: l.removeFile,
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: enabled
                            ? () => widget.onRemove!(file)
                            : null,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileSubtitle extends StatefulWidget {
  const _FileSubtitle(this.file);
  final MediaAttachment file;

  @override
  State<_FileSubtitle> createState() => _FileSubtitleState();
}

class _FileSubtitleState extends State<_FileSubtitle> {
  late final _length = File(widget.file.localPath).length();

  @override
  Widget build(BuildContext context) {
    final label = AppLocalizations.of(context)!.openWithAnotherApp;
    Widget subtitle(int? bytes) {
      if (bytes == null) return Text(label);
      final size = bytes >= 1048576
          ? '${(bytes / 1048576).toStringAsFixed(2)} MB'
          : '${(bytes / 1024).ceil()} KB';
      return Text('$size · $label');
    }

    if (widget.file.fileSize != null) return subtitle(widget.file.fileSize);
    return FutureBuilder<int>(
      future: _length,
      builder: (_, snapshot) => subtitle(snapshot.data),
    );
  }
}

class _VideoPreview extends StatelessWidget {
  const _VideoPreview({required this.path, this.wide = false});
  final String path;
  final bool wide;
  static final _cache = <(String, int), Future<Uint8List?>>{};
  static Future<void> _queue = Future.value();

  Future<Uint8List?> _thumbnail() {
    final width = wide ? 720 : 240;
    final key = (path, width);
    final cached = _cache.remove(key);
    if (cached != null) return _cache[key] = cached;
    if (_cache.length >= 24) _cache.remove(_cache.keys.first);
    final result = _queue.then((_) async {
      try {
        return await FlutterVideoThumbnailPlus.thumbnailData(
          video: path,
          imageFormat: ImageFormat.jpeg,
          maxWidth: width,
          quality: 80,
        );
      } on PlatformException {
        return null;
      } on MissingPluginException {
        return null;
      }
    });
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return _cache[key] = result;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(color: colors.surfaceContainerHighest);
    return SizedBox(
      width: wide ? double.infinity : 72,
      height: wide ? double.infinity : 42,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          fit: StackFit.expand,
          children: [
            FutureBuilder<Uint8List?>(
              future: _thumbnail(),
              builder: (context, snapshot) {
                final bytes = snapshot.data;
                if (bytes == null || bytes.isEmpty) return placeholder;
                return Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => placeholder,
                );
              },
            ),
            Center(
              child: CircleAvatar(
                radius: wide ? 26 : 14,
                backgroundColor: Colors.black54,
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: wide ? 34 : 22,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
