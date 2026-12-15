import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:strawhut/app/app.dart';
import 'package:strawhut/app/routes.dart';
import 'package:strawhut/core/file_io/file_io_service.dart';
import 'package:strawhut/core/integrity/integrity_service.dart';
import 'package:strawhut/data/models/card_meta.dart';
import 'package:strawhut/data/models/format_version.dart';
import 'package:strawhut/data/models/integrity_info.dart';
import 'package:strawhut/data/models/parsed_straw_file.dart';
import 'package:strawhut/data/models/straw_content.dart';
import 'package:strawhut/data/models/straw_file.dart';
import 'package:strawhut/presentation/dialogs/migration_dialog/migration_dialog.dart';
import 'package:strawhut/presentation/providers/card_provider.dart';
import 'package:strawhut/presentation/providers/crypto_provider.dart';
import 'package:strawhut/presentation/screens/reader/reader_screen.dart';

class _CountingReader extends FileIOService {
  final calls = <String>[];

  @override
  Future<ParsedStrawFile> readStrawFileFromBytes(Uint8List bytes) async =>
      _card('STRAW ${bytes.last}');

  @override
  Future<ParsedStrawFile> readStrawPngFromBytes(Uint8List bytes) async =>
      _card('PNG ${bytes.last}');

  ParsedStrawFile _card(String title) {
    calls.add(title);
    return ParsedStrawFile(
      strawFile: StrawFile(
        formatVersion: const FormatVersion(2, 1, 0),
        meta: CardMeta(
          title: title,
          publisherAlias: 'Alice',
          publishDate: '2026-01-01T00:00:00Z',
          isAnonymous: false,
        ),
        content: const StrawContent(
          encryptionAlgorithm: 'AES-256-GCM',
          chunkSize: 1024,
          totalChunks: 1,
          originalPayloadSize: 42,
        ),
        integrity: const IntegrityInfo(hash: '', hashAlgorithm: 'HMAC-SHA256'),
      ),
      chunks: const [],
    );
  }
}

void main() {
  const channel = MethodChannel('com.strawhut.strawhut/file_saver');
  SharedMediaFile shared(String name) => SharedMediaFile(
        path: 'content://example/$name',
        type: SharedMediaType.file,
      );
  for (final pngFirst in [false, true]) {
    testWidgets(
      'shares open exactly once and latest wins, PNG first = $pngFirst',
      (tester) async {
        final original = ReceiveSharingIntent.instance;
        final stream = StreamController<List<SharedMediaFile>>.broadcast();
        final reader = _CountingReader();
        final delayed = Completer<Uint8List>();
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'readSharedContent');
          final uri = (call.arguments as Map)['uri'] as String;
          if (uri.endsWith('slow.straw')) return delayed.future;
          if (uri.endsWith('missing')) return null;
          if (uri.endsWith('legacy')) {
            final hash = {'hash': '', 'hash_algorithm': 'SHA-256'};
            final json = {
              'format_version': '1.1.0',
              'meta': const CardMeta(
                title: 'Legacy',
                publisherAlias: 'Alice',
                publishDate: '2026-01-01T00:00:00Z',
                isAnonymous: false,
              ).toJson(),
              'content': {
                'encrypted_data': 'AA==',
                'iv': 'AA==',
                'encryption_algorithm': 'AES-256-GCM',
              },
              'integrity': hash,
            };
            hash['hash'] = IntegrityService().computeHash(jsonEncode(json));
            return utf8.encode(jsonEncode(json));
          }
          if (uri.endsWith('.png')) {
            return Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10, 2]);
          }
          return Uint8List.fromList([...'STRAWHUT'.codeUnits, 1]);
        });
        ReceiveSharingIntent.setMockValues(
          initialMedia: [shared(pngFirst ? 'first.png' : 'first.straw')],
          mediaStream: stream.stream,
        );
        addTearDown(() async {
          messenger.setMockMethodCallHandler(channel, null);
          ReceiveSharingIntent.instance = original;
          await stream.close();
          appRouter.go('/');
        });
        await tester.pumpWidget(
          ProviderScope(
            overrides: [fileIOServiceProvider.overrideWithValue(reader)],
            child: const StrawHutApp(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ReaderScreen), findsOneWidget);
        final first = pngFirst ? 'PNG 2' : 'STRAW 1';
        final second = pngFirst ? 'STRAW 1' : 'PNG 2';
        expect(reader.calls, [first]);
        expect(find.text(first), findsWidgets);
        stream.add([shared('slow.straw')]);
        await tester.pump();
        stream.add([
          shared(pngFirst ? 'second.straw' : 'second.png'),
          shared('ignored.straw'),
        ]);
        await tester.pumpAndSettle();
        delayed.complete(Uint8List.fromList([...'STRAWHUT'.codeUnits, 3]));
        await tester.pumpAndSettle();
        expect(reader.calls, [first, second]);
        expect(find.text(first), findsNothing);
        expect(find.text(second), findsWidgets);
        expect(find.byType(BottomSheet), findsOneWidget);
        stream.add([shared('missing')]);
        await tester.pumpAndSettle();
        expect(reader.calls, hasLength(2));
        expect(find.byType(SnackBar, skipOffstage: false), findsOneWidget);
        stream.add([shared('legacy')]);
        await tester.pumpAndSettle();
        expect(find.byType(MigrationDialog), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(ReaderScreen)),
        );
        expect(container.read(pendingFileBytesProvider), isNull);
        await tester.tap(
          find.descendant(
            of: find.byType(MigrationDialog),
            matching: find.byType(TextButton),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ReaderScreen), findsNothing);
        expect(reader.calls, hasLength(2));
      },
      variant: const TargetPlatformVariant({TargetPlatform.android}),
    );
  }
}
