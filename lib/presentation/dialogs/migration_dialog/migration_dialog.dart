import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:strawhut/core/migration/migration_service.dart';
import 'package:strawhut/l10n/l10n.dart';
import 'package:strawhut/presentation/providers/migration_provider.dart';

class MigrationDialog extends ConsumerStatefulWidget {
  const MigrationDialog({
    required this.bytes,
    required this.fileName,
    super.key,
  });

  final Uint8List bytes;
  final String fileName;

  static Future<void> show(
    BuildContext context, {
    required Uint8List bytes,
    required String fileName,
  }) =>
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => MigrationDialog(bytes: bytes, fileName: fileName),
      );

  @override
  ConsumerState<MigrationDialog> createState() => _MigrationDialogState();
}

class _MigrationDialogState extends ConsumerState<MigrationDialog> {
  final _input = TextEditingController();
  LegacyCard? _card;
  String? _error;
  String? _saved;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    try {
      _card = ref.read(migrationServiceProvider).parseLegacy(widget.bytes);
    } on Object {
      // JSON 字段类型错误或摘要不匹配时不请求用户输入密钥。
      _card = null;
    }
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _migrate() async {
    if (_busy || _card == null) return;
    final l10n = AppLocalizations.of(context)!;
    if (_input.text.isEmpty) {
      setState(
        () => _error = _card!.content.kdfAlgorithm == null
            ? l10n.migrationKeyRequired
            : l10n.passphraseHint,
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final name = '${p.basenameWithoutExtension(widget.fileName)}_migrated';
      final path = Platform.isAndroid
          ? '${name}_${DateTime.now().microsecondsSinceEpoch}.straw'
          : await FilePicker.saveFile(
              fileName: '$name.straw',
              type: FileType.custom,
              allowedExtensions: ['straw'],
            );
      if (path == null || !mounted) return;
      final result = await ref.read(migrationServiceProvider).migrateLegacy(
            card: _card!,
            credential: _input.text,
            outputPath: path,
          );
      if (!mounted) return;
      if (result.success) {
        _input.clear();
        _saved = Platform.isAndroid ? '${l10n.migrationDownloads}/$path' : path;
      } else {
        _error = result.errorMessage == 'credential'
            ? l10n.migrationInputError
            : l10n.migrationOutputError;
      }
    } on Object {
      if (mounted) _error = l10n.migrationOutputError;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final canMigrate = _card != null && _saved == null;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(l10n.migrationTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_card == null)
              Text(l10n.cardReadFailed)
            else if (_saved != null) ...[
              Text(l10n.migrationSuccess),
              const SizedBox(height: 12),
              SelectableText(_saved!),
            ] else ...[
              Text(l10n.legacyFileFormatMessage),
              const SizedBox(height: 16),
              TextField(
                controller: _input,
                enabled: !_busy,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: _card!.content.kdfAlgorithm == null
                      ? l10n.legacyKeyLabel
                      : l10n.passphraseLabel,
                ),
                onSubmitted: (_) => _migrate(),
              ),
              if (_busy) const LinearProgressIndicator(),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: Text(canMigrate ? l10n.cancel : l10n.returnHome),
          ),
          if (canMigrate)
            FilledButton(
              onPressed: _busy ? null : _migrate,
              child: Text(l10n.performMigration),
            ),
        ],
      ),
    );
  }
}
