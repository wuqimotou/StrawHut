import 'dart:io';
import 'dart:typed_data';

import 'package:strawhut/core/crypto/crypto_constants.dart';
import 'package:strawhut/core/crypto/crypto_models.dart';
import 'package:strawhut/core/crypto/crypto_service.dart';
import 'package:strawhut/core/file_io/binary_header.dart';
import 'package:strawhut/core/file_io/file_io_service.dart';
import 'package:strawhut/core/integrity/integrity_service.dart';
import 'package:strawhut/core/utils/cancellation_token.dart';
import 'package:strawhut/core/utils/memory_utils.dart';
import 'package:strawhut/data/models/card_meta.dart';
import 'package:strawhut/data/models/format_version.dart';
import 'package:strawhut/data/models/integrity_info.dart';
import 'package:strawhut/data/models/straw_content.dart';
import 'package:strawhut/data/models/straw_file.dart';

/// 普通发布和旧版迁移共用同一套 v2.1 容器和完整性规则。
Uint8List buildCardContainer({
  required ICryptoService cryptoService,
  required IntegrityService integrityService,
  required FileIOService fileIOService,
  required CardMeta meta,
  required StrawContent content,
  required List<ChunkInfo> chunks,
  required Uint8List key,
}) {
  final header = _header(meta, content);
  final hmacKey = cryptoService.deriveHmacKey(key);
  try {
    return fileIOService
        .buildBinaryFileBytesWithIntegrity(
          strawFileForHash: header,
          chunks: chunks,
          integritySink: integrityService.createIntegritySink(
            strawFileForHash: header,
            hmacKey: hmacKey,
          ),
        )
        .bytes;
  } finally {
    MemoryUtils.wipeBytes(hmacKey);
  }
}

StrawFile _header(CardMeta meta, StrawContent content, {String hash = ''}) =>
    StrawFile(
      formatVersion: FormatVersion.fromString(STRAW_FORMAT_VERSION),
      meta: meta,
      content: content,
      integrity: IntegrityInfo(
        hash: hash,
        hashAlgorithm: HASH_ALGORITHM_HMAC_SHA256,
      ),
    );

/// 将 v2.1 文件写入未发布的临时路径。写入器只持有当前分块，
/// 等所有分块写完再回填固定长度的 HMAC，失败由调用方清理临时文件。
Future<void> writeStreamedCard({
  required ICryptoService cryptoService,
  required IntegrityService integrityService,
  required File output,
  required String sourcePath,
  required PayloadMetadata payloadMetadata,
  required Uint8List key,
  required CardMeta meta,
  required CancellationToken cancellationToken,
  required String? saltBase64,
  required String? kdfAlgorithm,
  required int? kdfIterations,
  void Function(int, int)? onProgress,
  int chunkSize = DEFAULT_CHUNK_SIZE,
}) async {
  cancellationToken.throwIfCancelled();
  final file = await output.open(mode: FileMode.writeOnly);
  try {
    late final StrawContent content;
    late final IntegritySink sink;
    late final int reserved;
    var written = 0;
    final result = await cryptoService.encryptStream(
      sourcePath: sourcePath,
      payloadMetadata: payloadMetadata,
      key: key,
      chunkSize: chunkSize,
      cancellationToken: cancellationToken,
      onProgress: onProgress,
      onChunk: (chunk, total, size) async {
        cancellationToken.throwIfCancelled();
        if (written == 0) {
          content = StrawContent(
            encryptionAlgorithm: ENCRYPTION_ALGORITHM_AES_256_GCM,
            chunkSize: chunkSize,
            totalChunks: total,
            originalPayloadSize: size,
            saltBase64: saltBase64,
            kdfAlgorithm: kdfAlgorithm,
            kdfIterations: kdfIterations,
          );
          final hmacKey = cryptoService.deriveHmacKey(key);
          try {
            sink = integrityService.createIntegritySink(
              strawFileForHash: _header(meta, content),
              hmacKey: hmacKey,
            );
          } finally {
            MemoryUtils.wipeBytes(hmacKey);
          }
          // 摘要使用固定的前缀和 64 个十六进制字符。
          final placeholder = HMAC_SHA256_HASH_PREFIX + '0' * 64;
          reserved =
              encodeBinaryHeader(_header(meta, content, hash: placeholder))
                  .length;
          await file.setPosition(reserved);
        }
        final length = (ByteData(4)
              ..setUint32(0, chunk.encryptedData.length, Endian.little))
            .buffer
            .asUint8List();
        sink
          ..updateChunkIv(chunk.iv)
          ..updateChunkLength(length)
          ..updateChunkCipher(chunk.encryptedData);
        await file.writeFrom(chunk.iv);
        await file.writeFrom(length);
        await file.writeFrom(chunk.encryptedData);
        written++;
      },
    );
    cancellationToken.throwIfCancelled();
    if (written == 0 ||
        written != result.totalChunks ||
        written != content.totalChunks) {
      throw const FormatException('Incomplete encrypted card');
    }
    final header =
        encodeBinaryHeader(_header(meta, content, hash: sink.finalize()));
    if (header.length != reserved) {
      throw const FormatException('Unexpected header size');
    }
    await file.setPosition(0);
    await file.writeFrom(header);
    await file.flush();
  } finally {
    await file.close();
  }
}
