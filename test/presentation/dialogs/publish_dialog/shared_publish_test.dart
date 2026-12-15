import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:strawhut/core/crypto/crypto_constants.dart';
import 'package:strawhut/core/crypto/crypto_models.dart';
import 'package:strawhut/core/crypto/crypto_service.dart';
import 'package:strawhut/core/file_io/file_selection_service.dart';
import 'package:strawhut/core/integrity/integrity_service.dart';
import 'package:strawhut/core/utils/cancellation_token.dart';
import 'package:strawhut/l10n/l10n.dart';
import 'package:strawhut/presentation/dialogs/publish_dialog/publish_dialog.dart';
import 'package:strawhut/presentation/dialogs/publish_dialog/widgets/key_display.dart';
import 'package:strawhut/presentation/providers/crypto_provider.dart';
import 'package:strawhut/presentation/providers/editor_provider.dart';

class _Crypto extends CryptoService {
  _Crypto() : super(IntegrityService());

  @override
  Future<GeneratedKey> generateKey() async {
    final key = Uint8List(32);
    return GeneratedKey(bytes: key, base64: base64Encode(key));
  }

  @override
  Future<EncryptResult> encrypt({
    required Uint8List payloadBytes,
    required PayloadMetadata payloadMetadata,
    required Uint8List key,
    int chunkSize = DEFAULT_CHUNK_SIZE,
    void Function(int current, int total)? onProgress,
    bool useV21Security = true,
    CancellationToken? cancellationToken,
  }) async {
    return EncryptResult(
      chunks: [ChunkInfo(iv: Uint8List(16), encryptedData: Uint8List(32))],
      chunkSize: chunkSize,
      totalChunks: 1,
      originalPayloadSize: payloadBytes.length,
    );
  }
}

class _Files extends FileSelectionService {
  int attempts = 0;

  @override
  Future<String?> saveFileBytes({
    required String fileName,
    required Uint8List bytes,
    required String fileType,
  }) async {
    expect(fileName, 'Demo.straw');
    expect(bytes.take(8), STRAW_MAGIC_BYTES);
    attempts++;
    return attempts == 1 ? null : fileName;
  }
}

void main() {
  testWidgets(
    'cancelled primary save retains the draft and retry shows the key',
    (tester) async {
      tester.view.physicalSize = const Size(780, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final files = _Files();
      const delta = r'[{"insert":"example\n"}]';
      final scope = ProviderContainer(
        overrides: [
          fileSelectionServiceProvider.overrideWithValue(files),
          cryptoServiceProvider.overrideWithValue(_Crypto()),
        ],
      );
      addTearDown(scope.dispose);
      scope.read(editorContentProvider.notifier).updateContent(delta);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => PublishDialog.show(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'Demo');
      await tester.enterText(find.byType(TextFormField).at(1), 'Alice');
      await tester.pumpAndSettle();
      final publish = find.text('生成并加密');
      await tester.tap(publish);
      await tester.pumpAndSettle();
      expect(files.attempts, 1);
      expect(scope.read(editorContentProvider), delta);
      expect(find.byType(KeyDisplay), findsNothing);
      await tester.tap(publish);
      await tester.pumpAndSettle();
      expect(files.attempts, 2);
      expect(scope.read(editorContentProvider), isEmpty);
      expect(find.byType(KeyDisplay), findsOneWidget);
      expect(find.text('Demo.straw'), findsOneWidget);
    },
    variant: const TargetPlatformVariant(
      {TargetPlatform.windows, TargetPlatform.android},
    ),
  );
}
