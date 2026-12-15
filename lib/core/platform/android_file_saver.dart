import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Platform channel wrapper for Android MediaStore-based file saving.
///
/// Uses [MediaStore](https://developer.android.com/training/data-storage/shared/media)
/// to save files to the proper system folders:
/// - `.straw` / `.key` → System Downloads folder
/// - `.png` → System Pictures folder
class AndroidFileSaver {
  static const _channel = MethodChannel('com.strawhut.strawhut/file_saver');

  static Future<String?> copyToStorage({
    required String sourcePath,
    required String fileName,
    required String mimeType,
  }) async {
    try {
      return await _channel.invokeMethod<String>('copyToStorage', {
        'sourcePath': sourcePath,
        'fileName': fileName,
        'mimeType': mimeType,
      });
    } on PlatformException {
      return null;
    }
  }

  /// 二进制卡片返回本次创建的缓存路径，图片和旧 JSON 返回字节。
  static Future<Object> openSharedContent(String uri) async {
    final value = await _channel.invokeMethod<Object>(
      'readSharedContent',
      {'uri': uri, 'preferPath': true},
    );
    if (value is String || value is Uint8List) return value!;
    throw const FileSystemException();
  }

  static Future<Uint8List> readBytes(String path) async {
    final uri = Uri.tryParse(path);
    if (uri?.scheme == 'content') {
      final bytes = await _channel
          .invokeMethod<Uint8List>('readSharedContent', {'uri': path});
      if (bytes == null) throw const FileSystemException();
      return bytes;
    }
    return (uri?.scheme == 'file' ? File.fromUri(uri!) : File(path))
        .readAsBytes();
  }

  /// Save a file to the system Downloads folder using MediaStore.
  ///
  /// Returns the content URI of the saved file, or null if save failed.
  /// Only works on Android; returns null on other platforms.
  static Future<String?> saveToDownloads({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
    bool exclusive = false,
  }) async {
    try {
      final result = await _channel.invokeMethod<String>('saveToDownloads', {
        if (exclusive) 'exclusive': true,
        'fileName': fileName,
        'mimeType': mimeType,
        'bytes': bytes,
      });
      return result;
    } on PlatformException catch (e) {
      debugPrint('AndroidFileSaver: saveToDownloads failed: ${e.message}');
      return null;
    }
  }

  /// Save a PNG image to the system Pictures folder using MediaStore.
  ///
  /// Returns the content URI of the saved image, or null if save failed.
  /// Only works on Android; returns null on other platforms.
  static Future<String?> saveToPictures({
    required String fileName,
    required Uint8List bytes,
  }) async {
    try {
      final result = await _channel.invokeMethod<String>('saveToPictures', {
        'fileName': fileName,
        'bytes': bytes,
      });
      return result;
    } on PlatformException catch (e) {
      debugPrint('AndroidFileSaver: saveToPictures failed: ${e.message}');
      return null;
    }
  }

  /// Save a media file (image/video) to the appropriate system folder using MediaStore.
  ///
  /// - Images -> Pictures folder
  /// - Videos -> Movies folder
  /// - Audio -> Music folder
  /// Returns the content URI of the saved file, or null if save failed.
  static Future<String?> saveMediaToAlbum({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    try {
      final result = await _channel.invokeMethod<String>('saveMediaToAlbum', {
        'fileName': fileName,
        'mimeType': mimeType,
        'bytes': bytes,
      });
      return result;
    } on PlatformException catch (e) {
      debugPrint('AndroidFileSaver: saveMediaToAlbum failed: ${e.message}');
      return null;
    }
  }
}
