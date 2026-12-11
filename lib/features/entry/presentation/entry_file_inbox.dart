import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Keeps incoming files queued until a workspace is ready to confirm import.
class EntryFileInbox extends ChangeNotifier {
  static final instance = EntryFileInbox();
  static const _channel = MethodChannel('entries/entry_files');
  final _files = Queue<String>();
  bool _started = false;
  bool _reading = false;
  bool _readAgain = false;

  String? take() => _files.isEmpty ? null : _files.removeFirst();

  Future<void> start() async {
    if (_started || !(Platform.isAndroid || Platform.isIOS)) return;
    _started = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'fileReady') await _receive();
    });
    await _receive();
  }

  Future<void> _receive() async {
    if (_reading) {
      _readAgain = true;
      return;
    }
    _reading = true;
    try {
      do {
        _readAgain = false;
        final paths = await _channel.invokeListMethod<String>('takeFiles');
        _files.addAll(paths ?? const []);
      } while (_readAgain);
      if (_files.isNotEmpty) notifyListeners();
    } on MissingPluginException {
      // A full native rebuild enables opening entry files from other apps.
    } on PlatformException {
      _files.add('');
      notifyListeners();
    } finally {
      _reading = false;
    }
  }

  Future<void> discard(String path) async {
    if (path.isEmpty) return;
    if (!RegExp(r'^entrynote-(incoming|import-picked)-')
        .hasMatch(File(path).uri.pathSegments.last)) {
      return;
    }
    try {
      await File(path).delete();
    } on FileSystemException {
      // The system can also remove temporary incoming files.
    }
  }
}
