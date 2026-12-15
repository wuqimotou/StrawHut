import 'dart:typed_data';

import 'package:strawhut/core/crypto/crypto_constants.dart';
import 'package:strawhut/core/crypto/crypto_models.dart';
import 'package:strawhut/core/crypto/crypto_service.dart';
import 'package:strawhut/core/integrity/integrity_service.dart';
import 'package:strawhut/core/utils/cancellation_token.dart';
import 'package:strawhut/core/utils/memory_utils.dart';
import 'package:strawhut/core/utils/temp_file_manager.dart';
import 'package:strawhut/data/models/integrity_info.dart';
import 'package:strawhut/data/models/parsed_straw_file.dart';
import 'package:strawhut/data/models/straw_file.dart';

/// 校验通过后才将临时文件的清理责任交给阅读页。
Future<DecryptResult?> decryptCard({
  required ICryptoService crypto,
  required IntegrityService integrity,
  required ParsedStrawFile parsed,
  required String? path,
  required Uint8List key,
  required CancellationToken token,
  required void Function(double) progress,
  Future<String> Function()? createTempPath,
}) async {
  token.throwIfCancelled();
  final file = parsed.strawFile;
  final content = file.content;
  final current = file.formatVersion.minor == BINARY_FORMAT_MINOR_V21;
  final header = StrawFile(
    formatVersion: file.formatVersion,
    meta: file.meta,
    content: content,
    integrity:
        IntegrityInfo(hash: '', hashAlgorithm: file.integrity.hashAlgorithm),
  );
  void report(int done, int total) {
    if (total > 0) progress(0.05 + done / total * 0.85);
  }

  void verify(int done, int total) {
    if (total > 0) progress(0.90 + done / total * 0.09);
  }

  final hmacKey = current ? crypto.deriveHmacKey(key) : null;
  String? pending;
  try {
    final DecryptResult result;
    final String hash;
    if (path != null &&
        path.toLowerCase().endsWith('.straw') &&
        (parsed.chunks.isEmpty ||
            content.originalPayloadSize > 10 * 1024 * 1024)) {
      final sink = integrity.createIntegritySink(
        strawFileForHash: header,
        hmacKey: hmacKey,
      );
      pending = await (createTempPath?.call() ??
          TempFileManager.generateRandomTempPath());
      token.throwIfCancelled();
      final stream = await crypto.decryptStream(
        strawFilePath: path,
        key: key,
        targetPath: pending,
        chunkSize: content.chunkSize,
        originalPayloadSize: content.originalPayloadSize,
        cancellationToken: token,
        useV21Security: current,
        integritySink: sink,
        onProgress: report,
      );
      result = DecryptResult(
        payloadMetadata: stream.payloadMetadata,
        payloadBytes: Uint8List(0),
        decryptedFilePath: pending,
      );
      hash = sink.finalize();
    } else {
      result = await crypto.decrypt(
        chunks: parsed.chunks,
        key: key,
        chunkSize: content.chunkSize,
        originalPayloadSize: content.originalPayloadSize,
        cancellationToken: token,
        useV21Security: current,
        onProgress: report,
      );
      token.throwIfCancelled();
      hash = hmacKey == null
          ? await integrity.computeHashFromChunks(
              strawFile: header,
              chunks: parsed.chunks,
              cancellationToken: token,
              onProgress: verify,
            )
          : await integrity.computeHmacFromChunks(
              strawFile: header,
              chunks: parsed.chunks,
              hmacKey: hmacKey,
              cancellationToken: token,
              onProgress: verify,
            );
    }
    token.throwIfCancelled();
    if (hash != file.integrity.hash) return null;
    progress(1);
    token.throwIfCancelled();
    pending = null;
    return result;
  } finally {
    if (hmacKey != null) MemoryUtils.wipeBytes(hmacKey);
    if (pending != null) await TempFileManager.deleteTempFile(pending);
  }
}
