import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_test/flutter_test.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:strawhut/core/crypto/crypto_models/payload_metadata.dart';
import 'package:strawhut/core/crypto/crypto_models/source_type.dart';
import 'package:strawhut/core/crypto/crypto_service.dart';
import 'package:strawhut/core/file_io/file_io_service.dart';
import 'package:strawhut/core/file_io/legacy_card.dart';
import 'package:strawhut/core/integrity/integrity_service.dart';
import 'package:strawhut/core/migration/migration_service.dart';
import 'package:strawhut/core/platform/intent_handler.dart';
import 'package:strawhut/core/utils/cover_image_service.dart';
import 'package:strawhut/data/models/card_meta.dart';
import 'package:strawhut/data/models/format_version.dart';
import 'package:strawhut/data/models/integrity_info.dart';
import 'package:strawhut/data/models/parsed_straw_file.dart';
import 'package:strawhut/data/models/straw_content.dart';
import 'package:strawhut/data/models/straw_file.dart';

class _FailedReadback extends FileIOService {
  bool attempted = false;

  @override
  Future<ParsedStrawFile> readStrawFileFromBytes(Uint8List bytes) async {
    attempted = true;
    throw const FormatException('Cannot parse saved copy');
  }
}

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('card_roundtrip');
  });
  tearDown(() async {
    await dir.delete(recursive: true);
  });

  test('shared local paths and file URIs work without an extension', () async {
    final source = File('${dir.path}/shared data');
    final handler = IntentHandler();
    final png = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);
    await source.writeAsBytes(png);
    for (final path in [source.path, source.uri.toString()]) {
        final card = await handler.readCard(
          SharedMediaFile(path: path, type: SharedMediaType.file),
        );
        final (data, name) = card.data!;
      expect(data, png);
      expect(name, endsWith('.png'));
    }
  });

  test('readback failure rejects and removes the new desktop copy', () async {
    final integrity = IntegrityService();
    final crypto = CryptoService(integrity);
    final io = _FailedReadback();
    final path = '${dir.path}/rejected.straw';
    final result = await MigrationService(
      cryptoService: crypto,
      integrityService: integrity,
      fileIOService: io,
    ).migrateFromDecryptedContent(
      deltaJson: r'[{"insert":"demo\n"}]',
      meta: const CardMeta(
        title: 'Demo',
        publisherAlias: 'Alice',
        publishDate: '2026-01-01T00:00:00Z',
        isAnonymous: false,
      ),
      key: (await crypto.generateKey()).bytes,
      outputPath: path,
    );
    expect(io.attempted, isTrue);
    expect(result.success, isFalse);
    expect(File(path).existsSync(), isFalse);
  });

  for (final minor in [0, 1]) {
    test('round trip 2.$minor', () async {
      final integrity = IntegrityService();
      final crypto = CryptoService(integrity);
      final io = FileIOService();
      final key = (await crypto.generateKey()).bytes;
      final current = minor == 1;
      final payload = Uint8List.fromList(utf8.encode('多块内容' * 40));
      final enc = await crypto.encrypt(
        payloadBytes: payload,
        chunkSize: 128,
        payloadMetadata: const PayloadMetadata(
          sourceType: SourceType.richText,
          originalExtension: 'delta',
        ),
        key: key,
        useV21Security: current,
      );
      StrawFile header(String hash) => StrawFile(
            formatVersion: FormatVersion(2, minor, 0),
            meta: const CardMeta(
              title: 'Demo',
              publisherAlias: 'Alice',
              publishDate: '2026-01-01T00:00:00Z',
              isAnonymous: false,
            ),
            content: StrawContent(
              encryptionAlgorithm: 'AES-256-GCM',
              chunkSize: enc.chunkSize,
              totalChunks: enc.totalChunks,
              originalPayloadSize: payload.length,
              saltBase64: base64Encode(Uint8List(16)),
            ),
            integrity: IntegrityInfo(
              hash: hash,
              hashAlgorithm: current ? 'HMAC-SHA256' : 'SHA-256',
            ),
          );
      // Historical wire format independent of the production header encoder.
      Uint8List serialize(String hash) {
        final json = utf8.encode(header(hash).assembleHeaderToJson());
        final out = BytesBuilder()
          ..add(ascii.encode('STRAWHUT'))
          ..add([2, 0, minor, 0]);
        void length(int n) => out.add(
              (ByteData(4)..setUint32(0, n, Endian.little))
                  .buffer
                  .asUint8List(),
            );
        length(json.length);
        out.add(json);
        for (final chunk in enc.chunks) {
          out.add(chunk.iv);
          length(chunk.encryptedData.length);
          out.add(chunk.encryptedData);
        }
        return out.takeBytes();
      }

      final hmacKey = crypto.deriveHmacKey(key);
      final hash = current
          ? integrity.computeHmacFromBytes(serialize(''), hmacKey)
          : integrity.computeHashFromBytes(serialize(''));
      expect(
        io.buildBinaryFileBytes(strawFile: header(hash), chunks: enc.chunks),
        serialize(hash),
      );
      final parsed = await io.readStrawFileFromBytes(serialize(hash));
      final s = parsed.strawFile;
      final c = s.content;
      final result = await crypto.decrypt(
        chunks: parsed.chunks,
        key: key,
        chunkSize: c.chunkSize,
        originalPayloadSize: c.originalPayloadSize,
        useV21Security: s.formatVersion.minor == 1,
      );
      expect(result.payloadBytes, payload);
      final blank = StrawFile(
        formatVersion: s.formatVersion,
        meta: s.meta,
        content: c,
        integrity: IntegrityInfo(
          hash: '',
          hashAlgorithm: s.integrity.hashAlgorithm,
        ),
      );
      expect(blank.assembleHeaderToJson(), header('').assembleHeaderToJson());
      final expected = current
          ? await integrity.computeHmacFromChunks(
              strawFile: blank,
              chunks: parsed.chunks,
              hmacKey: hmacKey,
            )
          : await integrity.computeHashFromChunks(
              strawFile: blank,
              chunks: parsed.chunks,
            );
      final sink = integrity.createIntegritySink(
        strawFileForHash: blank,
        hmacKey: current ? hmacKey : null,
      );
      final path = '${dir.path}/source.straw';
      await File(path).writeAsBytes(serialize(hash));
      final loaded = await io.readStrawFileHeader(path);
      expect(loaded.chunks, isEmpty);
      expect(loaded.strawFile, s);
      final streamed = await crypto.decryptStream(
        strawFilePath: path,
        targetPath: '${dir.path}/result',
        key: key,
        chunkSize: c.chunkSize,
        originalPayloadSize: c.originalPayloadSize,
        integritySink: sink,
        useV21Security: current,
      );
      expect(await File(streamed.targetPath).readAsBytes(), payload);
      final fromFile = current
          ? await integrity.computeHmacFromStrawFile(
              strawFile: blank,
              filePath: path,
              hmacKey: hmacKey,
            )
          : await integrity.computeHashFromStrawFile(
              strawFile: blank,
              filePath: path,
            );
      expect([expected, sink.finalize(), fromFile], everyElement(hash));
    });
  }

  for (final negotiated in [false, true]) {
    test('JSON v1.1 to v2.1, negotiated = $negotiated', () async {
      final integrity = IntegrityService();
      final crypto = CryptoService(integrity);
      final io = FileIOService();
      final service = MigrationService(
        cryptoService: crypto,
        integrityService: integrity,
        fileIOService: io,
      );
      final salt = Uint8List(16);
      const passphrase = 'Demo passphrase';
      const iterations = 100000;
      final key = negotiated
          ? await crypto.deriveKeyFromPassphrase(
              passphrase: passphrase,
              salt: salt,
              iterations: iterations,
            )
          : (await crypto.generateKey()).bytes;
      const delta = r'[{"insert":"旧卡片\n"}]';
      final iv = enc.IV.fromSecureRandom(16);
      final cipher =
          enc.Encrypter(enc.AES(enc.Key(key), mode: enc.AESMode.gcm));
      final digest = {'hash': '', 'hash_algorithm': 'SHA-256'};
      final old = {
        'format_version': '1.1.0',
        'meta': {
          'publisher_alias': 'Alice',
          'publish_date': '2026-01-01T00:00:00Z',
          'title': 'Demo',
          'is_anonymous': false,
          'tags': ['旧卡片'],
        },
        'content': {
          'encrypted_data': cipher.encrypt(delta, iv: iv).base64,
          'encryption_algorithm': 'AES-256-GCM',
          'iv': iv.base64,
          'salt': base64Encode(salt),
          'kdf_algorithm': negotiated ? 'PBKDF2-HMAC-SHA256' : null,
          'kdf_iterations': negotiated ? iterations : null,
        },
        'integrity': digest,
      };
      digest['hash'] = integrity.computeHash(jsonEncode(old));
      final bytes = utf8.encode('\ufeff \n${jsonEncode(old)}');
      final source = await File('${dir.path}/legacy.straw').writeAsBytes(bytes);
      expect(await MigrationService.isOldFormatFile(source.path), isTrue);
      final card = service.parseLegacy(bytes);
      if (!negotiated) {
        final png = await CoverImageService.embedStrawData(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
          ),
          bytes,
        );
        await expectLater(
          io.readStrawPngFromBytes(png),
          throwsA(
            isA<LegacyCardFound>().having((e) => e.bytes, 'bytes', bytes),
          ),
        );
      }
      final destination = '${dir.path}/copy.straw';
      final input = negotiated ? passphrase : base64Encode(key);
      Future<MigrationResult> migrate(String path, String credential) =>
          service.migrateLegacy(
            card: card,
            credential: credential,
            outputPath: path,
          );
      final wrong =
          negotiated ? 'wrong passphrase' : base64Encode(Uint8List(32));
      expect((await migrate(destination, wrong)).success, isFalse);
      expect(File(destination).existsSync(), isFalse);
      expect((await migrate(source.path, input)).success, isFalse);
      final result = await migrate(destination, input);
      expect(result.success, isTrue, reason: result.errorMessage);
      expect(await source.readAsBytes(), bytes);
      final parsed = await io.readStrawFile(destination);
      final s = parsed.strawFile;
      expect(s.meta, card.meta);
      expect(s.formatVersion.toString(), '2.1.0');
      expect(s.integrity.hashAlgorithm, 'HMAC-SHA256');
      expect(s.content.saltBase64, card.content.saltBase64);
      expect(s.content.kdfIterations, card.content.kdfIterations);
      expect(s.content.kdfAlgorithm, card.content.kdfAlgorithm);
      final decrypted = await crypto.decrypt(
        chunks: parsed.chunks,
        key: key,
        chunkSize: s.content.chunkSize,
        originalPayloadSize: s.content.originalPayloadSize,
        useV21Security: true,
      );
      expect(utf8.decode(decrypted.payloadBytes), delta);
      old['format_version'] = '1.0.0';
      expect(
        () => service.parseLegacy(utf8.encode(jsonEncode(old))),
        throwsFormatException,
      );
    });
  }

  test('migration to reader contract', () async {
    final integrity = IntegrityService();
    final crypto = CryptoService(integrity);
    final io = FileIOService();
    final key = (await crypto.generateKey()).bytes;
    const delta = r'[{"insert":"demo\n"}]';
    final path = '${dir.path}/sample_migrated.straw';
    final result = await MigrationService(
      cryptoService: crypto,
      integrityService: integrity,
      fileIOService: io,
    ).migrateFromDecryptedContent(
      deltaJson: delta,
      meta: const CardMeta(
        title: 'Demo',
        publisherAlias: 'Alice',
        publishDate: '2026-01-01T00:00:00Z',
        isAnonymous: false,
      ),
      key: key,
      outputPath: path,
    );
    expect(result.success, isTrue, reason: result.errorMessage);
    final parsed = await io.readStrawFile(path);
    final s = parsed.strawFile;
    final c = s.content;
    final payload = await crypto.decrypt(
      chunks: parsed.chunks,
      key: key,
      chunkSize: c.chunkSize,
      originalPayloadSize: c.originalPayloadSize,
      useV21Security: s.formatVersion.minor == 1,
    );
    expect(utf8.decode(payload.payloadBytes), delta);
    final blank = StrawFile(
      formatVersion: s.formatVersion,
      meta: s.meta,
      content: c,
      integrity: IntegrityInfo(
        hash: '',
        hashAlgorithm: s.integrity.hashAlgorithm,
      ),
    );
    final expected = await integrity.computeHmacFromChunks(
      strawFile: blank,
      chunks: parsed.chunks,
      hmacKey: crypto.deriveHmacKey(key),
    );
    expect(s.integrity.hash, expected);
  });
}
