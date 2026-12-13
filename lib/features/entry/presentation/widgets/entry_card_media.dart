import 'dart:io';
import 'dart:math' as math;

import 'package:entrynote/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/media_attachment.dart';
import 'entry_audio_player.dart';
import 'entry_file_list.dart';
import 'entry_photo_gallery.dart';

/// Only public attachments are present here. No private text is decoded.
class CardAttachments {
  CardAttachments(List<MediaAttachment> files) {
    for (final file in files) {
      switch (file.fileType.toLowerCase()) {
        case 'photo':
        case 'image':
          photos.add(file);
        case 'audio':
          audio.add(file);
        default:
          documents.add(file);
      }
    }
  }

  final photos = <MediaAttachment>[];
  final audio = <MediaAttachment>[];
  final documents = <MediaAttachment>[];
}

class AttachmentCounts extends StatelessWidget {
  const AttachmentCounts({super.key, required this.files});
  final CardAttachments files;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final color = Theme.of(context).colorScheme.primary;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (items, icon, name) in [
            (files.photos, Icons.image_outlined, l.images),
            (files.audio, Icons.mic_none, l.audio),
            (files.documents, Icons.attach_file, l.files),
          ])
            if (items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Tooltip(
                  message: name,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 14, color: color),
                      const SizedBox(width: 2),
                      Text(
                        items.length.toString(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// The note text uses the space left after reserving the interactive parts.
class LargeCardBody extends StatelessWidget {
  const LargeCardBody({
    super.key,
    required this.files,
    required this.text,
    required this.enabled,
  });
  final CardAttachments files;
  final String text;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final hasPhotos = files.photos.isNotEmpty;
    final hasAudio = files.audio.isNotEmpty;
    final hasText = text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasText || !(hasPhotos || hasAudio))
          Expanded(
            flex: hasAudio ? 1 : 2,
            child: Text(
              hasText ? text : AppLocalizations.of(context)!.noTextYet,
              overflow: TextOverflow.ellipsis,
              maxLines: hasPhotos ? (hasAudio ? 2 : 4) : 12,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (hasPhotos)
          Expanded(
            flex: 3,
            child: Padding(
              padding: EdgeInsets.only(top: hasText ? 6 : 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (
                    var i = 0;
                    i < math.min(files.photos.length, 3);
                    i++
                  ) ...[
                    if (i != 0) const SizedBox(width: 6),
                    Expanded(
                      child: _PhotoTile(
                        photos: files.photos,
                        index: i,
                        enabled: enabled,
                        feed: false,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (hasAudio) ...[
          if (!hasPhotos && !hasText) const Spacer(),
          const SizedBox(height: 6),
          CardAudioPlayer(attachments: files.audio, enabled: enabled),
          if (!hasPhotos && !hasText) const Spacer(),
        ],
      ],
    );
  }
}

class FeedCardBody extends StatelessWidget {
  const FeedCardBody({
    super.key,
    required this.files,
    required this.text,
    required this.enabled,
    required this.onRead,
  });
  final CardAttachments files;
  final String text;
  final bool enabled;
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.copyWith(
      fontSize: 15,
      height: 1.45,
      color: Theme.of(context).colorScheme.onSurface,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (text.trim().isNotEmpty)
          LayoutBuilder(
            builder: (context, constraints) {
              final painter = TextPainter(
                text: TextSpan(text: text, style: style),
                maxLines: 7,
                textScaler: MediaQuery.textScalerOf(context),
                textDirection: Directionality.of(context),
                locale: Localizations.localeOf(context),
              )..layout(maxWidth: constraints.maxWidth);
              final truncated = painter.didExceedMaxLines;
              painter.dispose();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    maxLines: 7,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                  if (truncated)
                    TextButton(
                      onPressed: enabled ? onRead : null,
                      child: Text(AppLocalizations.of(context)!.readMore),
                    ),
                ],
              );
            },
          ),
        if (files.photos.isNotEmpty) ...[
          const SizedBox(height: 8),
          _FeedPhotos(photos: files.photos, enabled: enabled),
        ],
        if (files.audio.isNotEmpty) ...[
          const SizedBox(height: 10),
          EntryAudioPlayer(attachments: files.audio, isEnabled: enabled),
        ],
        if (files.documents.isNotEmpty) ...[
          const SizedBox(height: 8),
          EntryFileList(
            files: files.documents,
            isEnabled: enabled,
            inFeed: true,
          ),
        ],
      ],
    );
  }
}

// Matching size buckets share Flutter's bounded ImageCache across scrolling,
// rebuilding the grid and resolving the aspect ratio of the selected page.
ImageProvider _photoProvider(MediaAttachment photo, bool feed) {
  final limit = feed ? 1600 : 640;
  return ResizeImage(
    FileImage(File(photo.localPath)),
    width: limit,
    height: limit,
    policy: ResizeImagePolicy.fit,
  );
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    required this.photos,
    required this.index,
    required this.enabled,
    required this.feed,
  });
  final List<MediaAttachment> photos;
  final int index;
  final bool enabled, feed;

  @override
  Widget build(BuildContext context) {
    final photo = photos[index];
    final more = !feed && index == 2 ? photos.length - 3 : 0;
    final label = photo.displayName?.trim();
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: enabled
            ? () => EntryPhotoGallery.open(
                context,
                photos,
                index,
                fullscreen: true,
              )
            : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image(
              image: _photoProvider(photo, feed),
              fit: feed ? BoxFit.contain : BoxFit.cover,
              semanticLabel: label?.isNotEmpty == true
                  ? label
                  : AppLocalizations.of(context)!.image,
              errorBuilder: (_, _, _) =>
                  const Center(child: Icon(Icons.broken_image_outlined)),
            ),
            if (more > 0)
              ColoredBox(
                color: Colors.black54,
                child: Center(
                  child: Text(
                    '+$more',
                    style: const TextStyle(
                      fontSize: 20,
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FeedPhotos extends StatefulWidget {
  const _FeedPhotos({required this.photos, required this.enabled});
  final List<MediaAttachment> photos;
  final bool enabled;

  @override
  State<_FeedPhotos> createState() => _FeedPhotosState();
}

class _FeedPhotosState extends State<_FeedPhotos> {
  final _pages = PageController(keepPage: false);
  int _index = 0;
  double _ratio = 4 / 3;
  ImageStream? _stream;
  late final _listener = ImageStreamListener(
    (info, sync) {
      final aspect = info.image.width / info.image.height;
      info.dispose();
      if (!mounted || aspect == _ratio) return;
      if (sync) {
        _ratio = aspect;
      } else {
        setState(() => _ratio = aspect);
      }
    },
    onError: (_, _) {
      if (mounted && _ratio != 4 / 3) setState(() => _ratio = 4 / 3);
    },
  );

  void _resolve() {
    _stream?.removeListener(_listener);
    _stream = _photoProvider(
      widget.photos[_index],
      true,
    ).resolve(createLocalImageConfiguration(context));
    _stream!.addListener(_listener);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(_FeedPhotos old) {
    super.didUpdateWidget(old);
    if (_index >= widget.photos.length) {
      _index = widget.photos.length - 1;
    }
    if (old.photos[_index].localPath != widget.photos[_index].localPath ||
        old.photos.length != widget.photos.length) {
      _resolve();
    }
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.photos.length;
    final caption = widget.photos[_index].displayName?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final height = (constraints.maxWidth / _ratio).clamp(
              88.0,
              math.max(160.0, MediaQuery.sizeOf(context).height * .85),
            );
            return AnimatedSize(
              duration: const Duration(milliseconds: 180),
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: height.toDouble(),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PageView.builder(
                      controller: _pages,
                      scrollBehavior: ScrollConfiguration.of(context).copyWith(
                        dragDevices: {
                          ...ScrollConfiguration.of(context).dragDevices,
                          PointerDeviceKind.mouse,
                        },
                      ),
                      physics: count == 1 || !widget.enabled
                          ? const NeverScrollableScrollPhysics()
                          : null,
                      itemCount: count,
                      onPageChanged: (page) {
                        if (_index == page) return;
                        setState(() => _index = page);
                        _resolve();
                      },
                      itemBuilder: (_, i) => _PhotoTile(
                        photos: widget.photos,
                        index: i,
                        enabled: widget.enabled,
                        feed: true,
                      ),
                    ),
                    if (count > 1)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              child: Text(
                                '${_index + 1} / $count',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        if (caption.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              caption,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
