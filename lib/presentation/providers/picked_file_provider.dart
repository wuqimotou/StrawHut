import 'dart:typed_data';

import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'picked_file_provider.g.dart';

/// 内容来源模式
enum ContentSourceMode {
  /// 编辑器内容（富文本模式）
  editor,

  /// 上传文件（文件加密模式）
  fileUpload,
}

/// 已选文件信息
class PickedFileInfo {
  const PickedFileInfo({
    required this.fileName,
    required this.fileSize, required this.extension, this.fileBytes,
    this.filePath,
  });

  final String fileName;

  /// 仅在选择器没有提供可读路径但已返回字节时使用。
  final Uint8List? fileBytes;

  final int fileSize;
  final String extension;

  /// 选择器或拖放提供的本地文件路径，发布时按块处理。
  final String? filePath;

  /// 是否应使用流式加密
  bool get useStreamEncryption => filePath != null;
}

@riverpod
class PickedFile extends _$PickedFile {
  @override
  PickedFileInfo? build() => null;

  void setFile(PickedFileInfo? info) {
    state = info;
  }

  void clear() {
    state = null;
  }
}
