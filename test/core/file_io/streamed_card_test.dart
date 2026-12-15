import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:strawhut/core/crypto/crypto_models.dart';
import 'package:strawhut/core/crypto/crypto_service.dart';
import 'package:strawhut/core/crypto/native/native_crypto_service.dart';
import 'package:strawhut/core/crypto/native/platform_crypto_channel.dart';
import 'package:strawhut/core/file_io/card_container.dart';
import 'package:strawhut/core/file_io/card_decryption.dart';
import 'package:strawhut/core/file_io/card_publisher.dart';
import 'package:strawhut/core/file_io/file_io_service.dart';
import 'package:strawhut/core/file_io/file_selection_service.dart';
import 'package:strawhut/core/integrity/integrity_service.dart';
import 'package:strawhut/core/platform/intent_handler.dart';
import 'package:strawhut/core/utils/cancellation_token.dart';
import 'package:strawhut/data/models/card_meta.dart';

const meta = CardMeta(
  title: 'Demo',
  publisherAlias: 'Alice',
  publishDate: '2026-01-01T00:00:00Z',
  isAnonymous: false,
);
const payload = PayloadMetadata(
  sourceType: SourceType.rawFile,
  originalExtension: 'bin',
  originalFileName: '测试.bin',
);

class _Channel extends Fake implements PlatformCryptoChannel {}

class _Files extends FileSelectionService {
  _Files(this.path);
  String? path;
  KeyExport keyResult = KeyExport.saved;
  @override
  bool get isAndroid => false;
  @override
  Future<String?> selectSavePath(String fileName, String fileType) async =>
      path;

  @override
  Future<String?> saveFile({
    required String fileName,
    required String content,
    required String fileType,
  }) async {
    if (keyResult == KeyExport.failed) throw const FileSystemException();
    if (keyResult == KeyExport.cancelled) return null;
    final key = File('$path.key');
    await key.writeAsString(content);
    return key.path;
  }
}

class _AndroidFiles extends FileSelectionService {
  @override
  bool get isAndroid => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final integrity = IntegrityService();
  final crypto = CryptoService(integrity);
  final io = FileIOService();
  late Directory dir;
  late File source;
  late File target;
  late _Files files;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('strawhut-stream');
    source = File('${dir.path}/raw.bin');
    await source
        .writeAsBytes(Uint8List.fromList(List.generate(8192, (i) => i % 251)));
    target = File('${dir.path}/card.straw');
    files = _Files(target.path);
  });
  tearDown(() => dir.delete(recursive: true));

  Future<PublishedCard?> publish({
    CancellationToken? token,
    void Function(double)? progress,
    bool export = false,
  }) =>
      publishCard(
        crypto: crypto,
        integrity: integrity,
        io: io,
        files: files,
        meta: meta,
        payload: payload,
        sourcePath: source.path,
        token: token ?? CancellationToken(),
        progress: progress ?? (_) {},
        onCommitting: () {},
        exportKey: export,
      );

  test('Android file channel transfers paths and only releases owned copies',
      () async {
    const channel = MethodChannel('com.strawhut.strawhut/file_saver');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final handler = IntentHandler();
    final file = await source.copy(target.path);
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      final args = call.arguments as Map;
      if (call.method == 'readSharedContent') {
        expect(args['preferPath'], true);
        return file.path;
      }
      expect(args['sourcePath'], source.path);
      expect(args.containsKey('bytes'), isFalse);
      return 'content://saved/demo';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final local = await handler.readCard(
      SharedMediaFile(path: file.uri.toString(), type: SharedMediaType.file),
    );
    expect(await FileSystemEntity.identical(local.path!, file.path), isTrue);
    expect(local.data, isNull);
    await local.release();
    expect(file.existsSync(), isTrue);
    final cached = await handler.readCard(
      SharedMediaFile(
        path: 'content://provider/share',
        type: SharedMediaType.file,
      ),
    );
    expect(cached.data, isNull);
    expect(cached.path, file.path);
    await cached.release();
    expect(file.existsSync(), isFalse);
    final saved = await _AndroidFiles().saveFileFromPath(
      sourcePath: source.path,
      fileName: 'demo.mp4',
      fileType: 'mp4',
    );
    expect(saved, 'Movies/demo.mp4');
    expect(calls, ['readSharedContent', 'copyToStorage']);
  });

  for (final backend in <ICryptoService>[
    crypto,
    NativeCryptoService(integrity, _Channel()),
  ]) {
    test(
        'ordered streamed writes and verified readback using ${backend.runtimeType}',
        () async {
      final key = (await crypto.generateKey()).bytes;
      final progress = <int>[];
      await writeStreamedCard(
        cryptoService: backend,
        integrityService: integrity,
        output: target,
        sourcePath: source.path,
        payloadMetadata: payload,
        key: key,
        meta: meta,
        cancellationToken: CancellationToken(),
        saltBase64: null,
        kdfAlgorithm: null,
        kdfIterations: null,
        chunkSize: 512,
        onProgress: (done, total) {
          expect(done, lessThanOrEqualTo(total));
          progress.add(done);
        },
      );
      final parsed = await io.readStrawFileHeader(target.path);
      final count = parsed.strawFile.content.totalChunks;
      expect(count, greaterThan(8));
      expect(progress, List.generate(count, (i) => i + 1));
      final decoded = File('${dir.path}/verified.bin');
      final result = await decryptCard(
        crypto: backend,
        integrity: integrity,
        parsed: parsed,
        path: target.path,
        key: key,
        token: CancellationToken(),
        progress: (_) {},
        createTempPath: () async => decoded.path,
      );
      expect(result?.payloadMetadata.originalFileName, '测试.bin');
      expect(await decoded.readAsBytes(), await source.readAsBytes());
      final loaded = await io.readStrawFile(target.path);
      final buffered = await decryptCard(
        crypto: crypto,
        integrity: integrity,
        parsed: loaded,
        path: null,
        key: key,
        token: CancellationToken(),
        progress: (_) {},
      );
      expect(buffered?.payloadBytes, await source.readAsBytes());
      var consumed = 0;
      final enc = await backend.encryptStream(
        sourcePath: source.path,
        payloadMetadata: payload,
        key: key,
        chunkSize: 512,
        onChunk: (chunk, total, size) async {
          expect(size, 8192);
          expect(total, count);
          consumed++;
        },
      );
      expect(consumed, count);
      expect(enc.chunks, isEmpty);
    });
  }

  test(
      'cancelled picker and cancellation at the final chunk preserve destination',
      () async {
    files.path = null;
    expect(await publish(), isNull);
    expect(target.existsSync(), isFalse);
    files.path = target.path;
    await target.writeAsString('existing');
    final token = CancellationToken();
    await expectLater(
      publish(token: token, progress: (_) => token.cancel()),
      throwsA(isA<OperationCancelledException>()),
    );
    expect(await target.readAsString(), 'existing');
    expect(dir.listSync().whereType<Directory>(), isEmpty);
  });

  test('partial write, same source and copy failure preserve previous files',
      () async {
    await target.writeAsString('existing');
    await expectLater(
      files.saveGeneratedFile(
        sourcePath: source.path,
        fileName: 'test.straw',
        fileType: 'straw',
        write: (output) async {
          await output.writeAsString('partial');
          throw const FileSystemException();
        },
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(await target.readAsString(), 'existing');
    files.path = source.path;
    await expectLater(publish(), throwsA(isA<FileSystemException>()));
    expect(await source.length(), 8192);
    files.path = target.path;
    await files.saveFileFromPath(
      sourcePath: source.path,
      fileName: 'out.bin',
      fileType: 'bin',
    );
    expect(await target.readAsBytes(), await source.readAsBytes());
    await source.delete();
    await expectLater(
      files.saveFileFromPath(
        sourcePath: source.path,
        fileName: 'out.bin',
        fileType: 'bin',
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(await target.length(), 8192);
    expect(dir.listSync().whereType<Directory>(), isEmpty);
  });

  for (final status in [
    KeyExport.saved,
    KeyExport.cancelled,
    KeyExport.failed,
  ]) {
    test('card remains readable after optional key export $status', () async {
      files.keyResult = status;
      final result = (await publish(export: true))!;
      expect(result.keyExport, status);
      final key = base64Decode(result.keyBase64!);
      final parsed = await io.readStrawFile(result.path);
      final content = await decryptCard(
        crypto: crypto,
        integrity: integrity,
        parsed: parsed,
        path: null,
        key: key,
        token: CancellationToken(),
        progress: (_) {},
      );
      expect(content?.payloadBytes, await source.readAsBytes());
      expect(
        File('${target.path}.key').existsSync(),
        status == KeyExport.saved,
      );
    });
  }

  test('cancelling mid-file stops writes before committing', () async {
    final token = CancellationToken();
    final key = (await crypto.generateKey()).bytes;
    var committed = false;
    final completed = <int>[];
    await expectLater(
      files.saveGeneratedFile(
        fileName: 'test.straw',
        fileType: 'straw',
        sourcePath: source.path,
        cancellationToken: token,
        onCommitting: () => committed = true,
        write: (output) => writeStreamedCard(
          cryptoService: crypto,
          integrityService: integrity,
          output: output,
          sourcePath: source.path,
          payloadMetadata: payload,
          key: key,
          meta: meta,
          cancellationToken: token,
          saltBase64: null,
          kdfAlgorithm: null,
          kdfIterations: null,
          chunkSize: 512,
          onProgress: (done, total) {
            completed.add(done);
            if (done == 2) token.cancel();
          },
        ),
      ),
      throwsA(isA<OperationCancelledException>()),
    );
    expect(completed, [1, 2]);
    expect(committed, isFalse);
    expect(target.existsSync(), isFalse);
    expect(dir.listSync().whereType<Directory>(), isEmpty);
  });

  test('a failed integrity check cannot leave a temporary plaintext', () async {
    final result = (await publish())!;
    final original = await target.readAsBytes();
    final index =
        ascii.decode(original, allowInvalid: true).indexOf('hmac-sha256:');
    expect(index, greaterThan(0));
    final offset = index + 'hmac-sha256:'.length;
    original[offset] = original[offset] == 48 ? 49 : 48;
    await target.writeAsBytes(original);
    final temp = File('${dir.path}/unverified');
    final decoded = await decryptCard(
      crypto: crypto,
      integrity: integrity,
      parsed: await io.readStrawFileHeader(result.path),
      path: target.path,
      key: base64Decode(result.keyBase64!),
      token: CancellationToken(),
      progress: (_) {},
      createTempPath: () async => temp.path,
    );
    expect(decoded, isNull);
    expect(temp.existsSync(), isFalse);
  });

  test('cancelled verification removes the temporary plaintext', () async {
    final result = (await publish())!;
    final token = CancellationToken();
    final temp = File('${dir.path}/temp');
    await expectLater(
      decryptCard(
        crypto: crypto,
        integrity: integrity,
        parsed: await io.readStrawFileHeader(result.path),
        path: target.path,
        key: base64Decode(result.keyBase64!),
        token: token,
        progress: (v) {
          if (v == 1) token.cancel();
        },
        createTempPath: () async => temp.path,
      ),
      throwsA(isA<OperationCancelledException>()),
    );
    expect(temp.existsSync(), isFalse);
  });
}
