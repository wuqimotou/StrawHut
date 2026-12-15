import 'dart:convert';
import 'dart:typed_data';

import 'package:strawhut/core/crypto/crypto_constants.dart';
import 'package:strawhut/data/models/straw_file.dart';

/// 写入和校验共用同一编码，保留历史卡片的主、次版本。
Uint8List encodeBinaryHeader(StrawFile file) {
  final json = utf8.encode(file.assembleHeaderToJson());
  final bytes = Uint8List(MAGIC_BYTES_LENGTH + 8 + json.length)
    ..setAll(0, STRAW_MAGIC_BYTES)
    ..setAll(MAGIC_BYTES_LENGTH + 8, json);
  ByteData.sublistView(bytes, MAGIC_BYTES_LENGTH)
    ..setUint16(0, file.formatVersion.major, Endian.little)
    ..setUint16(2, file.formatVersion.minor, Endian.little)
    ..setUint32(4, json.length, Endian.little);
  return bytes;
}
