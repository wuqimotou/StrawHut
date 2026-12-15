// Run each size and mode in a separate flutter test process. See project-analysis/06-reproduction.md.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:strawhut/core/crypto/crypto_models.dart';
import 'package:strawhut/core/crypto/crypto_service.dart';
import 'package:strawhut/core/file_io/card_container.dart';
import 'package:strawhut/core/file_io/file_io_service.dart';
import 'package:strawhut/core/integrity/integrity_service.dart';
import 'package:strawhut/core/utils/cancellation_token.dart';
import 'package:strawhut/data/models/card_meta.dart';
import 'package:strawhut/data/models/straw_content.dart';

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

void main() {
  const mib = 1024 * 1024;
  const size = int.fromEnvironment('MIB', defaultValue: 10);
  const buffered = bool.fromEnvironment('BUFFERED');
  test(
    'card publication RSS',
    () async {
      final dir = await Directory.systemTemp.createTemp('strawhut-benchmark');
      addTearDown(() => dir.delete(recursive: true));
      final source = File('${dir.path}/source.bin');
      final input = await source.open(mode: FileMode.write);
      await input.truncate(size * mib);
      await input.close();
      final destination = File('${dir.path}/result.straw');
      final integrity = IntegrityService();
      final crypto = CryptoService(integrity);
      final key = (await crypto.generateKey()).bytes;
      final io = FileIOService();
      final before = ProcessInfo.currentRss;
      var peak = before;
      void sample() {
        peak = max(peak, ProcessInfo.currentRss);
      }

      final timer =
          Timer.periodic(const Duration(milliseconds: 20), (_) => sample());
      final watch = Stopwatch()..start();
      try {
        if (buffered) {
          final encrypted = await crypto.encryptStream(
            sourcePath: source.path,
            payloadMetadata: payload,
            key: key,
          );
          final bytes = buildCardContainer(
            cryptoService: crypto,
            integrityService: integrity,
            fileIOService: io,
            meta: meta,
            content: StrawContent(
              encryptionAlgorithm: 'AES-256-GCM',
              chunkSize: encrypted.chunkSize,
              totalChunks: encrypted.totalChunks,
              originalPayloadSize: encrypted.originalPayloadSize,
            ),
            chunks: encrypted.chunks,
            key: key,
          );
          sample();
          await destination.writeAsBytes(bytes, flush: true);
        } else {
          await writeStreamedCard(
            cryptoService: crypto,
            integrityService: integrity,
            output: destination,
            sourcePath: source.path,
            payloadMetadata: payload,
            key: key,
            meta: meta,
            cancellationToken: CancellationToken(),
            saltBase64: null,
            kdfAlgorithm: null,
            kdfIterations: null,
          );
        }
      } finally {
        watch.stop();
        sample();
        timer.cancel();
      }
      final parsed = await io.readStrawFileHeader(destination.path);
      expect(parsed.strawFile.content.originalPayloadSize, size * mib);
      stdout.writeln(
          'MEASURE sizeMiB=$size buffered=$buffered timeMs=${watch.elapsedMilliseconds} '
          'startMiB=${(before / mib).toStringAsFixed(1)} peakMiB=${(peak / mib).toStringAsFixed(1)} '
          'deltaMiB=${((peak - before) / mib).toStringAsFixed(1)}');
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
