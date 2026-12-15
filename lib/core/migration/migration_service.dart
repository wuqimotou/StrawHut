import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:strawhut/core/crypto/crypto_constants.dart';
import 'package:strawhut/core/crypto/crypto_models.dart';
import 'package:strawhut/core/crypto/crypto_service.dart';
import 'package:strawhut/core/file_io/card_container.dart';
import 'package:strawhut/core/file_io/file_io_service.dart';
import 'package:strawhut/core/file_io/legacy_card.dart';
import 'package:strawhut/core/integrity/integrity_service.dart';
import 'package:strawhut/core/platform/android_file_saver.dart';
import 'package:strawhut/core/utils/memory_utils.dart';
import 'package:strawhut/data/models/card_meta.dart';
import 'package:strawhut/data/models/format_version.dart';
import 'package:strawhut/data/models/integrity_info.dart';
import 'package:strawhut/data/models/straw_content.dart';
import 'package:strawhut/data/models/straw_file.dart';

/// 迁移结果
class MigrationResult {
  /// 创建迁移结果实例
  ///
  /// 参数：
  /// - [success] - 是否迁移成功
  /// - [outputPath] - 输出文件路径
  /// - [errorMessage] - 错误信息（仅失败时有值）
  const MigrationResult({
    required this.success,
    required this.outputPath,
    this.errorMessage,
  });

  /// 写出并回读校验成功。
  final bool success;

  /// 输出文件路径
  final String outputPath;

  /// 错误信息（仅失败时有值）
  final String? errorMessage;
}

/// 迁移服务
///
/// 将旧版 JSON 格式的 .straw 文件迁移到新版二进制格式。
/// 原文件只读，生成独立副本并验证该副本。
class MigrationService {
  /// 创建迁移服务实例
  ///
  /// 参数：
  /// - [cryptoService] - 加密服务实例
  /// - [integrityService] - 完整性校验服务实例
  /// - [fileIOService] - 文件 I/O 服务实例
  MigrationService({
    required ICryptoService cryptoService,
    required IntegrityService integrityService,
    required FileIOService fileIOService,
  })  : _cryptoService = cryptoService,
        _integrityService = integrityService,
        _fileIOService = fileIOService;

  final ICryptoService _cryptoService;
  final IntegrityService _integrityService;
  final FileIOService _fileIOService;

  static bool isOldFormat(Uint8List bytes) => isLegacyJson(bytes);

  static Future<bool> isOldFormatFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) return false;
    final reader = await file.open();
    try {
      return isOldFormat(await reader.read(1024));
    } finally {
      await reader.close();
    }
  }

  /// 旧版发布器以空 hash 序列化整个 JSON。保留字段顺序与可选字段。
  LegacyCard parseLegacy(Uint8List bytes) {
    final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final integrity = json['integrity'] as Map<String, dynamic>;
    final hash = integrity['hash'] as String;
    integrity['hash'] = '';
    if (FormatVersion.fromString(json['format_version'] as String).major != 1 ||
        integrity['hash_algorithm'] != HASH_ALGORITHM_SHA256 ||
        !_integrityService.verifyIntegrity(
          content: jsonEncode(json),
          expectedHash: hash,
        )) {
      throw const FormatException('Invalid legacy card');
    }
    final content =
        EncryptedContent.fromJson(json['content'] as Map<String, dynamic>);
    if (content.algorithm != ENCRYPTION_ALGORITHM_AES_256_GCM ||
        (content.kdfAlgorithm != null &&
            (content.kdfAlgorithm != KDF_ALGORITHM_PBKDF2 ||
                content.saltBase64 == null ||
                (content.kdfIterations ?? 0) <= 0))) {
      throw const FormatException('Unsupported legacy content');
    }
    return (
      meta: CardMeta.fromJson(json['meta'] as Map<String, dynamic>),
      content: content
    );
  }

  Future<MigrationResult> migrateLegacy({
    required LegacyCard card,
    required String credential,
    required String outputPath,
  }) async {
    final content = card.content;
    Uint8List? key;
    Uint8List? plaintext;
    try {
      key = content.kdfAlgorithm == null
          ? base64Decode(credential.trim())
          : await _cryptoService.deriveKeyFromPassphrase(
              passphrase: credential,
              salt: base64Decode(content.saltBase64!),
              iterations: content.kdfIterations!,
            );
      if (key.length != KEY_LENGTH_BYTES) throw const FormatException();
      plaintext = _cryptoService.decryptLegacyContent(
        encryptedDataBase64: content.encryptedDataBase64,
        ivBase64: content.ivBase64,
        key: key,
      );
      final delta = utf8.decode(plaintext);
      if (jsonDecode(delta) is! List) throw const FormatException();
      return await migrateFromDecryptedContent(
        deltaJson: delta,
        meta: card.meta,
        key: key,
        outputPath: outputPath,
        saltBase64: content.saltBase64,
        kdfAlgorithm: content.kdfAlgorithm,
        kdfIterations: content.kdfIterations,
      );
    } on Exception {
      return MigrationResult(
        success: false,
        outputPath: outputPath,
        errorMessage: 'credential',
      );
    } finally {
      if (key != null) MemoryUtils.wipeBytes(key);
      if (plaintext != null) MemoryUtils.wipeBytes(plaintext);
    }
  }

  /// 将已解密的富文本迁移到新版二进制卡片。
  ///
  /// [deltaJson]: 旧版解密后的 Delta JSON 字符串
  /// [meta]: 旧版的元数据
  /// [key]: 加密密钥（32 字节）
  /// [outputPath]: 新版文件输出路径
  /// [saltBase64]: 旧版协商密钥的盐值（可选）
  /// [kdfAlgorithm]: 旧版协商密钥的算法（可选）
  /// [kdfIterations]: 旧版协商密钥的迭代次数（可选）
  Future<MigrationResult> migrateFromDecryptedContent({
    required String deltaJson,
    required CardMeta meta,
    required Uint8List key,
    required String outputPath,
    String? saltBase64,
    String? kdfAlgorithm,
    int? kdfIterations,
  }) async {
    File? created;
    try {
      // 1. 使用新格式重新加密
      final payloadBytes = utf8.encode(deltaJson);
      const payloadMetadata = PayloadMetadata(
        sourceType: SourceType.richText,
        originalExtension: 'delta',
      );

      final encryptResult = await _cryptoService.encrypt(
        payloadBytes: payloadBytes,
        payloadMetadata: payloadMetadata,
        key: key,
      );

      // 2. 构建 StrawContent
      final strawContent = StrawContent(
        encryptionAlgorithm: ENCRYPTION_ALGORITHM_AES_256_GCM,
        chunkSize: encryptResult.chunkSize,
        totalChunks: encryptResult.totalChunks,
        originalPayloadSize: encryptResult.originalPayloadSize,
        saltBase64: saltBase64,
        kdfAlgorithm: kdfAlgorithm,
        kdfIterations: kdfIterations,
      );

      final bytes = buildCardContainer(
        cryptoService: _cryptoService,
        integrityService: _integrityService,
        fileIOService: _fileIOService,
        meta: meta,
        content: strawContent,
        chunks: encryptResult.chunks,
        key: key,
      );
      final Uint8List saved;
      if (Platform.isAndroid) {
        final uri = await AndroidFileSaver.saveToDownloads(
          fileName: outputPath,
          exclusive: true,
          mimeType: 'application/octet-stream',
          bytes: bytes,
        );
        if (uri == null) throw const FileSystemException();
        saved = await AndroidFileSaver.readBytes(uri);
      } else {
        created = await File(outputPath).create(exclusive: true);
        await created.writeAsBytes(bytes, flush: true);
        saved = await created.readAsBytes();
      }
      if (!listEquals(bytes, saved)) throw const FileSystemException();
      await _verify(saved, key, payloadBytes);
      return MigrationResult(success: true, outputPath: outputPath);
    } on Exception {
      if (created != null) {
        try {
          await created.delete();
        } on FileSystemException {
          // 仅清理本次新建的文件。保留原始写入或验证错误。
        }
      }
      return MigrationResult(
        success: false,
        outputPath: outputPath,
        errorMessage: 'output',
      );
    }
  }

  Future<void> _verify(
    Uint8List saved,
    Uint8List key,
    Uint8List expected,
  ) async {
    final parsed = await _fileIOService.readStrawFileFromBytes(saved);
    final file = parsed.strawFile;
    if (file.formatVersion.toString() != STRAW_FORMAT_VERSION ||
        file.integrity.hashAlgorithm != HASH_ALGORITHM_HMAC_SHA256) {
      throw const FormatException('Unexpected migrated format');
    }
    final hmacKey = _cryptoService.deriveHmacKey(key);
    try {
      final hash = await _integrityService.computeHmacFromChunks(
        strawFile: StrawFile(
          formatVersion: file.formatVersion,
          meta: file.meta,
          content: file.content,
          integrity: const IntegrityInfo(
            hash: '',
            hashAlgorithm: HASH_ALGORITHM_HMAC_SHA256,
          ),
        ),
        chunks: parsed.chunks,
        hmacKey: hmacKey,
      );
      if (file.integrity.hash != hash) throw const FormatException();
    } finally {
      MemoryUtils.wipeBytes(hmacKey);
    }
    final decrypted = await _cryptoService.decrypt(
      chunks: parsed.chunks,
      key: key,
      chunkSize: file.content.chunkSize,
      originalPayloadSize: file.content.originalPayloadSize,
      useV21Security: true,
    );
    try {
      if (!listEquals(decrypted.payloadBytes, expected)) {
        throw const FormatException();
      }
    } finally {
      MemoryUtils.wipeBytes(decrypted.payloadBytes);
    }
  }
}

typedef LegacyCard = ({CardMeta meta, EncryptedContent content});
