import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:strawhut/core/crypto/crypto_constants.dart';
import 'package:strawhut/core/crypto/crypto_models.dart';
import 'package:strawhut/core/crypto/crypto_service.dart';
import 'package:strawhut/core/file_io/card_container.dart';
import 'package:strawhut/core/file_io/file_io_service.dart';
import 'package:strawhut/core/file_io/file_selection_service.dart';
import 'package:strawhut/core/integrity/integrity_service.dart';
import 'package:strawhut/core/utils/cancellation_token.dart';
import 'package:strawhut/core/utils/cover_image_service.dart';
import 'package:strawhut/core/utils/memory_utils.dart';
import 'package:strawhut/data/models/card_meta.dart';
import 'package:strawhut/data/models/straw_content.dart';

enum KeyExport { skipped, saved, cancelled, failed }

typedef PublishedCard = ({String path, String? keyBase64, KeyExport keyExport});

/// 两种界面共用一次发布事务。主文件取消时返回 null，密钥导出单独报告。
Future<PublishedCard?> publishCard({
  required ICryptoService crypto,
  required IntegrityService integrity,
  required FileIOService io,
  required FileSelectionService files,
  required CardMeta meta,
  required PayloadMetadata payload,
  required CancellationToken token,
  required void Function(double) progress,
  required void Function() onCommitting,
  String? sourcePath,
  Uint8List? bytes,
  String? passphrase,
  bool png = false,
  Uint8List? cover,
  bool exportKey = false,
}) async {
  if ((bytes == null) == (sourcePath == null) || (png && sourcePath != null)) {
    throw ArgumentError(
      'Expected one input, with PNG limited to in-memory content',
    );
  }
  token.throwIfCancelled();
  final random = Random.secure();
  final salt = Uint8List.fromList(
    List.generate(SALT_LENGTH_BYTES, (_) => random.nextInt(256)),
  );
  final saltBase64 = base64Encode(salt);
  final algorithm = passphrase == null ? null : KDF_ALGORITHM_PBKDF2;
  final iterations = passphrase == null ? null : KDF_ITERATIONS;
  void report(int current, int total) {
    if (total > 0) progress(current / total);
  }

  Uint8List? owned;
  try {
    final generated = passphrase == null ? await crypto.generateKey() : null;
    final key = generated?.bytes ??
        await crypto.deriveKeyFromPassphrase(
          passphrase: passphrase!,
          salt: salt,
          cancellationToken: token,
        );
    owned = key;
    token.throwIfCancelled();
    final String? saved;
    if (sourcePath != null) {
      saved = await files.saveGeneratedFile(
        fileName: '${meta.title}.straw',
        fileType: 'straw',
        sourcePath: sourcePath,
        cancellationToken: token,
        onCommitting: onCommitting,
        write: (output) => writeStreamedCard(
          cryptoService: crypto,
          integrityService: integrity,
          output: output,
          sourcePath: sourcePath,
          payloadMetadata: payload,
          key: key,
          meta: meta,
          cancellationToken: token,
          saltBase64: saltBase64,
          kdfAlgorithm: algorithm,
          kdfIterations: iterations,
          onProgress: report,
        ),
      );
    } else {
      final encrypted = await crypto.encrypt(
        payloadBytes: bytes!,
        payloadMetadata: payload,
        key: key,
        cancellationToken: token,
        onProgress: report,
      );
      token.throwIfCancelled();
      final container = buildCardContainer(
        cryptoService: crypto,
        integrityService: integrity,
        fileIOService: io,
        meta: meta,
        key: key,
        chunks: encrypted.chunks,
        content: StrawContent(
          encryptionAlgorithm: ENCRYPTION_ALGORITHM_AES_256_GCM,
          chunkSize: encrypted.chunkSize,
          totalChunks: encrypted.totalChunks,
          originalPayloadSize: encrypted.originalPayloadSize,
          saltBase64: saltBase64,
          kdfAlgorithm: algorithm,
          kdfIterations: iterations,
        ),
      );
      final output = png
          ? await CoverImageService.createStrawPng(
              strawBinaryData: container,
              title: meta.title,
              publisherAlias: meta.publisherAlias,
              publishDate: meta.publishDate,
              tags: meta.tags,
              description: meta.description,
              isAnonymous: meta.isAnonymous,
              customImageBytes: cover,
            )
          : container;
      token.throwIfCancelled();
      onCommitting();
      final type = png ? 'png' : 'straw';
      saved = await files.saveFileBytes(
        fileName: '${meta.title}.$type',
        bytes: output,
        fileType: type,
      );
    }
    if (saved == null) return null;
    var status = KeyExport.skipped;
    if (exportKey && generated != null && !token.isCancelled) {
      try {
        final path = await files.saveFile(
          fileName: '${meta.title}.key',
          fileType: 'key',
          content: jsonEncode(
            _buildKeyFile(
              keyBase64: generated.base64,
              cardTitle: meta.title,
            ),
          ),
        );
        status = path != null ? KeyExport.saved : KeyExport.cancelled;
      } on Exception {
        status = KeyExport.failed;
      }
    }
    return (path: saved, keyBase64: generated?.base64, keyExport: status);
  } finally {
    if (owned != null) MemoryUtils.wipeBytes(owned);
    crypto.clearSensitiveData();
  }
}

Map<String, dynamic> _buildKeyFile({
  required String keyBase64,
  required String cardTitle,
}) {
  final now = DateTime.now().toUtc();
  final timestamp = '${now.toIso8601String().split('.').first}Z';
  final keyId = 'k_${now.millisecondsSinceEpoch}_${_generateRandomHex(4)}';

  return {
    'format_version': '1.0.0',
    'key_metadata': {
      'key_id': keyId,
      'created_at': timestamp,
      'associated_card_title': cardTitle,
      'key_algorithm': 'AES-256-GCM',
      'key_length_bits': 256,
    },
    'key_data': {'key_base64': keyBase64, 'encoding': 'base64'},
    'integrity': {'hash': '', 'hash_algorithm': 'SHA-256'},
  };
}

/// 生成指定长度的随机十六进制字符串
///
/// 参数：[length] - 生成的字节数（每个字节转换为 2 位十六进制）
/// 返回：随机十六进制字符串
String _generateRandomHex(int length) {
  final random = Random.secure();
  return List.generate(
    length,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}
