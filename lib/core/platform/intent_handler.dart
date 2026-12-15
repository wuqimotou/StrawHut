import 'dart:io';
import 'dart:typed_data';

import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:strawhut/core/platform/android_file_saver.dart';
import 'package:strawhut/core/utils/temp_file_manager.dart';

class SharedCardSource {
  const SharedCardSource.path(this.path, {this.temporary = false})
      : data = null;
  const SharedCardSource.bytes(this.data)
      : path = null,
        temporary = false;

  final String? path;
  final (Uint8List, String)? data;
  final bool temporary;

  Future<void> release() async {
    if (temporary) await TempFileManager.deleteTempFile(path!);
  }
}

/// Android 可能提供原始 URI，也可能由插件提供缓存文件路径。
class IntentHandler {
  final _plugin = ReceiveSharingIntent.instance;

  Stream<List<SharedMediaFile>> get sharedFilesStream =>
      _plugin.getMediaStream();

  Future<List<SharedMediaFile>> takeInitialFiles() async {
    final files = List<SharedMediaFile>.of(await _plugin.getInitialMedia());
    if (files.isNotEmpty) {
      try {
        await _plugin.reset();
      } on Exception {
        // 即使插件未能清理初始事件，仍应处理本次已收到的文件。
      }
    }
    return files;
  }

  Future<SharedCardSource> readCard(SharedMediaFile file) async {
    final uri = Uri.tryParse(file.path);
    final Uint8List bytes;
    if (uri?.scheme == 'content') {
      final input = await AndroidFileSaver.openSharedContent(file.path);
      if (input is String) return SharedCardSource.path(input, temporary: true);
      bytes = input as Uint8List;
    } else {
      final source =
          uri?.scheme == 'file' ? File.fromUri(uri!) : File(file.path);
      if (source.path.toLowerCase().endsWith('.straw')) {
        if (await source.length() == 0) throw const FormatException();
        return SharedCardSource.path(source.path);
      }
      bytes = await source.readAsBytes();
    }
    if (bytes.isEmpty) throw const FormatException();
    // 文件提供器可能只给出数字 ID，或插件缓存路径没有原始扩展名。
    const png = [137, 80, 78, 71, 13, 10, 26, 10];
    final isPng = bytes.length >= png.length &&
        png.asMap().entries.every((e) => bytes[e.key] == e.value);
    return SharedCardSource.bytes(
      (bytes, isPng ? 'shared.png' : 'shared.straw'),
    );
  }
}
