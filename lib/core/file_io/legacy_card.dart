import 'dart:typed_data';

/// PNG 载体中发现旧版 JSON，由阅读器交给迁移流程。
class LegacyCardFound implements Exception {
  const LegacyCardFound(this.bytes);
  final Uint8List bytes;
}

bool isLegacyJson(Uint8List bytes) {
  final bom = bytes.length >= 3 &&
      bytes[0] == 0xef &&
      bytes[1] == 0xbb &&
      bytes[2] == 0xbf;
  for (var i = bom ? 3 : 0; i < bytes.length; i++) {
    if (!const [9, 10, 13, 32].contains(bytes[i])) return bytes[i] == 0x7b;
  }
  return false;
}
