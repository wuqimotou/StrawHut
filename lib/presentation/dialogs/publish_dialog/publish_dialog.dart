// ignore_for_file: deprecated_member_use, Flutter 3.32 弃用 RadioListTile.groupValue/onChanged，待 RadioGroup 祖先 API 普及后统一迁移
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_scanner/media_scanner.dart';
import 'package:strawhut/app/neumorphic_tokens.dart';
import 'package:strawhut/core/crypto/crypto_models.dart';
import 'package:strawhut/core/file_io/card_publisher.dart';
import 'package:strawhut/core/utils/cancellation_token.dart';
import 'package:strawhut/core/utils/image_service.dart';
import 'package:strawhut/data/models/card_meta.dart';
import 'package:strawhut/l10n/l10n.dart';
import 'package:strawhut/presentation/dialogs/passphrase_vault_dialog/add_passphrase_dialog.dart';
import 'package:strawhut/presentation/dialogs/publish_dialog/widgets/export_options.dart';
import 'package:strawhut/presentation/dialogs/publish_dialog/widgets/key_display.dart';
import 'package:strawhut/presentation/dialogs/publish_dialog/widgets/meta_form.dart';
import 'package:strawhut/presentation/dialogs/publish_dialog/widgets/passphrase_input.dart';
import 'package:strawhut/presentation/dialogs/publish_dialog/widgets/publish_security_notices.dart';
import 'package:strawhut/presentation/providers/crypto_provider.dart';
import 'package:strawhut/presentation/providers/editor_provider.dart';
import 'package:strawhut/presentation/providers/passphrase_vault_provider.dart';
import 'package:strawhut/presentation/providers/picked_file_provider.dart';
import 'package:strawhut/presentation/widgets/neumorphic_button.dart';
import 'package:strawhut/presentation/widgets/neumorphic_container.dart';
import 'package:strawhut/presentation/widgets/neumorphic_icon.dart';

/// 发布对话框
///
/// 知识卡片加密发布的弹窗界面，支持两种内容来源和两种加密模式：
/// - 内容来源：
///   - 编辑器内容：富文本模式，从 Quill 编辑器获取 Delta JSON
///   - 上传文件：文件加密模式，直接加密原始文件字节
/// - 加密模式：
///   - 随机密钥模式：系统自动生成高强度随机密钥（默认推荐）
///   - 协商密钥模式：通过暗号派生密钥，适合口头分享
///
/// 架构位置：应用层（Presentation Layer）→ 对话框
/// 弹出方式：从 EditorScreen 点击"发布"按钮时调用
///
/// 完整发布流程：
/// 1. 选择内容来源（编辑器内容 / 上传文件）
/// 2. 填写元信息并选择加密模式后点击"生成并加密"
/// 3. 根据内容来源准备载荷数据和元数据
/// 4. 根据加密模式生成或派生密钥
/// 5. 使用 publishCard 保存主文件，路径输入采用分块写入
/// 6. 单独报告密钥文件导出结果，展示密钥或暗号分享提示
///
/// 组件结构：
/// - [MetaForm]: 元信息表单（标题、发布者、描述、标签、匿名模式）
/// - [PassphraseInput]: 暗号输入（协商密钥模式下使用）
/// - [KeyDisplay]: 密钥展示（Base64 密钥、复制按钮、安全提示）
/// - [ExportOptions]: 导出选项（是否导出 .key 文件）
class PublishDialog extends ConsumerStatefulWidget {
  /// 创建发布对话框实例
  const PublishDialog({super.key, this.initialMode}) : _mobile = false;
  const PublishDialog._mobile({this.initialMode}) : _mobile = true;
  final bool _mobile;

  /// 初始内容来源模式，用于从首页直接进入文件加密模式时锁定选项
  final ContentSourceMode? initialMode;

  /// 显示发布对话框的静态方法
  ///
  /// 参数：
  /// - [context] - BuildContext 对象
  /// - [initialMode] - 初始内容来源模式，传入时锁定该模式并隐藏选择器
  /// 返回：对话框关闭时的 Future
  static Future<void> show(
    BuildContext context, {
    ContentSourceMode? initialMode,
  }) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return Navigator.of(context).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (context) => PublishDialog._mobile(initialMode: initialMode),
        ),
      );
    }
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => PublishDialog(initialMode: initialMode),
    );
  }

  @override
  ConsumerState<PublishDialog> createState() => _PublishDialogState();
}

/// PublishDialog 的内部状态管理类
///
/// 负责管理发布流程的所有状态和业务逻辑：
/// - 内容来源选择（编辑器内容 / 上传文件）
/// - 文件选择和大小警告
/// - 表单状态和验证
/// - 加密模式选择
/// - 加密流程控制
/// - 文件保存操作
/// - 密钥展示和导出
class _PublishDialogState extends ConsumerState<PublishDialog> {
  /// MetaForm 组件的全局 Key，用于访问表单方法
  final _metaFormKey = GlobalKey<MetaFormState>();

  /// PassphraseInput 组件的全局 Key，用于访问暗号输入方法
  final _passphraseInputKey = GlobalKey<PassphraseInputState>();

  /// 加载状态（加密进行中）
  bool _isLoading = false;
  bool _committing = false;

  /// 取消中状态（用户点击取消后到加密实际停止期间）
  bool _isCancelling = false;

  /// 加密取消令牌
  CancellationToken? _cancellationToken;

  /// 加密进度（0.0 ~ 1.0），仅当 _isLoading 为 true 时有意义
  double _encryptProgress = 0;

  /// 进度回调 throttle：上一次 setState 时间，避免每块都触发 UI 重绘
  DateTime? _lastProgressUpdateTime;

  /// 节流式更新进度：每 100ms 或进度到达 1.0 时刷新 UI
  void _throttledSetProgress(double progress) {
    if (!mounted) return;
    final now = DateTime.now();
    final shouldUpdate = _lastProgressUpdateTime == null ||
        now.difference(_lastProgressUpdateTime!) >=
            const Duration(milliseconds: 100) ||
        progress >= 1.0;
    if (shouldUpdate) {
      _lastProgressUpdateTime = now;
      setState(() {
        _encryptProgress = progress;
      });
    }
  }

  @override
  void dispose() {
    _cancellationToken?.cancel();
    super.dispose();
  }

  /// 处理取消操作
  ///
  /// 非加载状态：关闭对话框。
  /// 加载状态：触发取消令牌，停止后续分块加密。
  void _handleCancel() {
    if (!_isLoading) {
      Navigator.pop(context);
      return;
    }
    if (_isCancelling || _committing) return;
    setState(() {
      _isCancelling = true;
    });
    _cancellationToken?.cancel();
  }

  /// 主文件落盘后才持有发布结果，密钥导出有独立状态。
  PublishedCard? _published;

  /// 是否导出 .key 文件
  bool _exportKeyFile = false;

  /// 内容来源模式
  late ContentSourceMode _contentSourceMode;

  /// 是否锁定内容来源模式（从首页直接进入文件加密时锁定）
  bool get _isContentSourceLocked => widget.initialMode != null;

  String _exportFormat = 'straw';

  /// 文件加密模式下只能选 .straw
  String get _effectiveExportFormat {
    if (_contentSourceMode == ContentSourceMode.fileUpload) {
      return 'straw';
    }
    return _exportFormat;
  }

  Uint8List? _customCoverBytes;

  /// 加密模式：'random' 为随机密钥模式，'negotiated' 为协商密钥模式
  String _encryptionMode = 'random';

  /// 文件拖放状态：是否有文件正在被拖入文件选择区域
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _contentSourceMode = widget.initialMode ?? ContentSourceMode.editor;
    if (widget.initialMode == ContentSourceMode.fileUpload) {
      _exportFormat = 'straw';
    }
  }

  /// 格式化文件大小为人类可读字符串
  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  /// 获取文件大小警告级别
  ///
  /// 根据文件大小返回不同的警告信息：
  /// - < 10MB: 无警告
  /// - 10-50MB: 提示
  /// - 50-200MB: 警告
  /// - 200MB-1GB: 强烈警告
  /// - >= 1GB: 严重警告
  _FileSizeWarning? _getFileSizeWarning(int fileSizeBytes) {
    const mb = 1024 * 1024;
    if (fileSizeBytes < 10 * mb) return null;
    if (fileSizeBytes < 50 * mb) {
      return _FileSizeWarning(
        level: _FileSizeWarningLevel.hint,
        message: '文件较大（${_formatFileSize(fileSizeBytes)}），加密/解密可能需要较长时间',
      );
    }
    if (fileSizeBytes < 200 * mb) {
      return _FileSizeWarning(
        level: _FileSizeWarningLevel.warning,
        message: '文件较大（${_formatFileSize(fileSizeBytes)}），加密/解密耗时较长，请耐心等待',
      );
    }
    if (fileSizeBytes < 1024 * mb) {
      return _FileSizeWarning(
        level: _FileSizeWarningLevel.strongWarning,
        message: '文件非常大（${_formatFileSize(fileSizeBytes)}），请预留足够的磁盘空间和处理时间',
      );
    }
    return _FileSizeWarning(
      level: _FileSizeWarningLevel.severe,
      message: '文件极大（${_formatFileSize(fileSizeBytes)}），缓存和输出都需要磁盘空间。是否继续？',
    );
  }

  /// 选择文件
  Future<void> _pickFile() async {
    final result = await FilePicker.pickFiles(withData: false);
    if (!mounted || result == null || result.files.isEmpty) return;
    final file = result.files.first;
    await _acceptFile(file.name, file.path, file.bytes);
  }

  Future<void> _acceptFile(String name, String? path, Uint8List? bytes) async {
    try {
      if (path == null && bytes == null) {
        _showError('无法读取文件，请先将文件保存到本地');
        return;
      }
      final size = path != null ? await File(path).length() : bytes!.length;
      if (!mounted) return;
      final dot = name.lastIndexOf('.');
      ref.read(pickedFileProvider.notifier).setFile(
            PickedFileInfo(
              fileName: name,
              fileSize: size,
              extension: dot > 0 ? name.substring(dot + 1) : '',
              filePath: path,
              fileBytes: path == null ? bytes : null,
            ),
          );
      _metaFormKey.currentState
          ?.updateTitle(dot > 0 ? name.substring(0, dot) : name);
      final warning = _getFileSizeWarning(size);
      if (warning != null) await _showFileSizeWarning(warning);
    } on Exception {
      _showError('无法读取文件信息');
    }
  }

  /// 显示文件大小警告对话框
  Future<void> _showFileSizeWarning(_FileSizeWarning warning) async {
    final tokens = NeumorphicTokens.ofContext(context);
    final colors = {
      _FileSizeWarningLevel.hint: tokens.inkSecondary,
      _FileSizeWarningLevel.warning: tokens.warning,
      _FileSizeWarningLevel.strongWarning: tokens.warning,
      _FileSizeWarningLevel.severe: tokens.error,
    };
    final icons = {
      _FileSizeWarningLevel.hint: StrawIcons.info,
      _FileSizeWarningLevel.warning: StrawIcons.warning,
      _FileSizeWarningLevel.strongWarning: StrawIcons.warning,
      _FileSizeWarningLevel.severe: StrawIcons.error,
    };

    final color = colors[warning.level]!;
    final icon = icons[warning.level]!;

    // 根据级别设置不同的标题和按钮文字
    String title;
    String cancelText;
    switch (warning.level) {
      case _FileSizeWarningLevel.hint:
        title = '文件较大';
        cancelText = '知道了';
      case _FileSizeWarningLevel.warning:
        title = '文件很大';
        cancelText = '返回';
      case _FileSizeWarningLevel.strongWarning:
        title = '文件超大';
        cancelText = '取消选择';
      case _FileSizeWarningLevel.severe:
        title = '文件极大';
        cancelText = '取消选择';
    }

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusXLarge),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    NeumorphicIcon(icon, size: 22, color: color),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceMd),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NeumorphicIcon(icon, size: 20, color: color),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        warning.message,
                        style: TextStyle(
                          fontSize: 14,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceLg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    NeumorphicButton(
                      label: cancelText,
                      onPressed: () => Navigator.pop(context, false),
                    ),
                    const SizedBox(width: 12),
                    NeumorphicButton(
                      label: '继续',
                      style: NeumorphicButtonStyle.primary,
                      onPressed: () => Navigator.pop(context, true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted && confirmed != true) {
      ref.read(pickedFileProvider.notifier).clear();
    }
  }

  /// 两端共用校验、进度、取消和发布结果处理。
  Future<void> _handlePublish() async {
    if (_isLoading) return;
    final l10n = AppLocalizations.of(context)!;

    // 步骤 1：验证表单
    if (!_metaFormKey.currentState!.validate()) return;

    // 协商密钥模式：验证暗号输入
    if (_encryptionMode == 'negotiated') {
      if (!_passphraseInputKey.currentState!.validate()) return;

      // 弱暗号确认
      final strength = _passphraseInputKey.currentState!.strength;
      if (strength == PassphraseStrength.weak) {
        final confirmed = await _showWeakPassphraseWarning();
        if (!confirmed || !mounted) return;
      }
    }

    // PNG 格式强确认：原图发送提醒（不可点击外部关闭）
    if (_effectiveExportFormat == 'png') {
      final confirmed = await _showPngOriginalImageWarning();
      if (!confirmed || !mounted) return;
    }

    // 文件上传模式：验证已选文件
    if (_contentSourceMode == ContentSourceMode.fileUpload) {
      final pickedFile = ref.read(pickedFileProvider);
      if (pickedFile == null) {
        _showError('请先选择要加密的文件');
        return;
      }
    }

    // 编辑器模式：检查内容是否为空
    if (_contentSourceMode == ContentSourceMode.editor) {
      final editorContent = ref.read(editorContentProvider);
      if (!_hasActualContent(editorContent)) {
        _showError('编辑器内容为空，无法发布');
        return;
      }

      if (ImageService.isTotalContentExceeded(editorContent)) {
        if (!mounted) return;
        final tokens = NeumorphicTokens.ofContext(context);
        final shouldProceed = await showDialog<bool>(
          context: context,
          builder: (context) => Dialog(
            backgroundColor: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusXLarge),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        NeumorphicIcon(
                          StrawIcons.warning,
                          size: 22,
                          color: tokens.warning,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '内容过大提示',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: tokens.spaceMd),
                    Text(
                      '当前卡片内容超过 10MB，可能影响加密/解密性能。是否继续发布？',
                      style: TextStyle(
                        fontSize: 14,
                        color: tokens.warning,
                      ),
                    ),
                    SizedBox(height: tokens.spaceLg),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        NeumorphicButton(
                          label: '取消',
                          onPressed: () => Navigator.pop(context, false),
                        ),
                        const SizedBox(width: 12),
                        NeumorphicButton(
                          label: '继续发布',
                          style: NeumorphicButtonStyle.primary,
                          onPressed: () => Navigator.pop(context, true),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        if (!mounted) return;
        if (shouldProceed != true) {
          setState(() {
            _isLoading = false;
          });
          return;
        }
      }
    }
    if (!mounted) return;
    final formState = _metaFormKey.currentState!;
    final passphrase = _encryptionMode == 'negotiated'
        ? _passphraseInputKey.currentState!.passphrase
        : null;
    final picked = _contentSourceMode == ContentSourceMode.fileUpload
        ? ref.read(pickedFileProvider)
        : null;
    if (_contentSourceMode == ContentSourceMode.fileUpload && picked == null) {
      return;
    }
    final payload = picked == null
        ? const PayloadMetadata(
            sourceType: SourceType.richText,
            originalExtension: 'delta',
          )
        : PayloadMetadata(
            sourceType: SourceType.rawFile,
            originalExtension: picked.extension,
            originalFileName: picked.fileName,
          );
    final meta = CardMeta(
      publisherAlias:
          formState.isAnonymous ? 'Anonymous' : formState.publisherAlias!,
      publishDate:
          '${DateTime.now().toUtc().toIso8601String().split('.').first}Z',
      title: formState.title,
      isAnonymous: formState.isAnonymous,
      tags: formState.tags,
      description: formState.description.isEmpty ? null : formState.description,
    );
    final token = CancellationToken();
    _cancellationToken = token;
    setState(() {
      _isLoading = true;
      _isCancelling = false;
      _lastProgressUpdateTime = null;
      _encryptProgress = 0;
    });
    try {
      final result = await publishCard(
        crypto: ref.read(cryptoServiceProvider),
        integrity: ref.read(integrityServiceProvider),
        io: ref.read(fileIOServiceProvider),
        files: ref.read(fileSelectionServiceProvider),
        meta: meta,
        payload: payload,
        token: token,
        progress: _throttledSetProgress,
        onCommitting: () {
          if (mounted) setState(() => _committing = true);
        },
        sourcePath: picked?.filePath,
        bytes: picked == null
            ? utf8.encode(ref.read(editorContentProvider))
            : (picked.filePath == null ? picked.fileBytes : null),
        passphrase: passphrase,
        png: _effectiveExportFormat == 'png',
        cover: _customCoverBytes,
        exportKey: _exportKeyFile,
      );
      if (result == null || !mounted) return;
      if (picked == null) {
        ref.read(editorContentProvider.notifier).clear();
      } else {
        ref.read(pickedFileProvider.notifier).clear();
      }
      _passphraseInputKey.currentState?.clear();
      setState(() => _published = result);
      if (defaultTargetPlatform == TargetPlatform.android &&
          _effectiveExportFormat == 'png') {
        await _notifyMediaStore(result.path);
      }
      if (!mounted) return;
      _showSuccess(l10n.publishSavedToPath(result.path));
    } on OperationCancelledException {
      return;
    } on Exception catch (e) {
      _showError(l10n.publishFailed(e.toString()));
      return;
    } finally {
      _cancellationToken = null;
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isCancelling = false;
          _committing = false;
          _encryptProgress = 0;
        });
      }
    }
    if (mounted && passphrase != null && passphrase.isNotEmpty) {
      final vault = ref.read(passphraseVaultServiceProvider);
      if (!await vault.containsPassphrase(passphrase) && mounted) {
        final shouldSave = await _showSavePassphrasePrompt();
        if ((shouldSave ?? false) && mounted) {
          final saved = await AddPassphraseDialog.show(
            context,
            initialPassphrase: passphrase,
          );
          if ((saved ?? false) && mounted) {
            ref.invalidate(passphraseEntriesProvider);
          }
        }
      }
    }
  }

  /// 显示弱暗号警告对话框
  ///
  /// 当暗号强度为 weak 时弹出确认对话框，
  /// 让用户选择返回修改或继续使用。
  ///
  /// 返回：true 表示用户确认继续，false 表示返回修改
  Future<bool> _showWeakPassphraseWarning() async {
    final l10n = AppLocalizations.of(context)!;
    final tokens = NeumorphicTokens.ofContext(context);
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusXLarge),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    NeumorphicIcon(
                      StrawIcons.warning,
                      size: 22,
                      color: tokens.warning,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        l10n.weakPassphraseTitle,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceMd),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NeumorphicIcon(
                      StrawIcons.warning,
                      size: 20,
                      color: tokens.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.passphraseWeakWarning,
                        style: TextStyle(
                          fontSize: 14,
                          color: tokens.warning,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NeumorphicIcon(
                      StrawIcons.info,
                      size: 20,
                      color: tokens.inkSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.passphraseWeakSuggestion,
                        style: TextStyle(
                          fontSize: 13,
                          color: tokens.inkSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceMd),
                Text(
                  l10n.passphraseWeakConfirm,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: tokens.textPrimary,
                  ),
                ),
                SizedBox(height: tokens.spaceLg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    NeumorphicButton(
                      label: l10n.backToEdit,
                      onPressed: () => Navigator.pop(context, false),
                    ),
                    const SizedBox(width: 12),
                    NeumorphicButton(
                      label: l10n.confirmContinue,
                      style: NeumorphicButtonStyle.primary,
                      onPressed: () => Navigator.pop(context, true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return result ?? false;
  }

  /// 显示 PNG 原图发送强确认对话框
  ///
  /// PNG 知识卡片将容器写入 tEXt 元数据，请发送原始文件。
  /// 在用户点击发布按钮后、实际加密前进行强确认（不可点击外部关闭）。
  ///
  /// 返回：true 表示用户确认了解并继续发布，false 表示返回
  Future<bool> _showPngOriginalImageWarning() async {
    final l10n = AppLocalizations.of(context)!;
    final tokens = NeumorphicTokens.ofContext(context);
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusXLarge),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    NeumorphicIcon(
                      StrawIcons.warning,
                      size: 22,
                      color: tokens.warning,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        l10n.pngOriginalImageConfirmTitle,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceMd),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NeumorphicIcon(
                      StrawIcons.warning,
                      size: 20,
                      color: tokens.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.pngOriginalImageConfirmBody,
                        style: TextStyle(
                          fontSize: 13,
                          color: tokens.warning,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceLg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    NeumorphicButton(
                      label: l10n.backToEdit,
                      onPressed: () => Navigator.pop(context, false),
                    ),
                    const SizedBox(width: 12),
                    NeumorphicButton(
                      label: l10n.confirmPublish,
                      style: NeumorphicButtonStyle.primary,
                      onPressed: () => Navigator.pop(context, true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return result ?? false;
  }

  /// 显示发布后保存暗号提示对话框
  ///
  /// 当协商密钥模式发布成功后，如果暗号不在保险库中，
  /// 提示用户是否保存暗号到保险库。
  ///
  /// 返回：true 表示用户选择保存，false 表示跳过
  Future<bool?> _showSavePassphrasePrompt() async {
    final l10n = AppLocalizations.of(context)!;
    final tokens = NeumorphicTokens.ofContext(context);
    return showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusXLarge),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    NeumorphicIcon(
                      StrawIcons.save,
                      size: 22,
                      color: tokens.inkPrimary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        l10n.saveAfterPublish,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceMd),
                Text(
                  l10n.saveAfterPublishDesc,
                  style: TextStyle(
                    fontSize: 14,
                    color: tokens.textSecondary,
                  ),
                ),
                SizedBox(height: tokens.spaceLg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    NeumorphicButton(
                      label: l10n.skipSave,
                      onPressed: () => Navigator.pop(context, false),
                    ),
                    const SizedBox(width: 12),
                    NeumorphicButton(
                      label: l10n.savePassphraseAction,
                      style: NeumorphicButtonStyle.primary,
                      onPressed: () => Navigator.pop(context, true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 检查编辑器是否有实际内容（非空白文档）
  ///
  /// Quill 的 Delta JSON 根结构为 ops 数组，直接解码为 List。
  /// 通过提取所有 insert 操作中的纯文本来判断。
  /// 如果纯文本 trim 后为空，但有图片等非文本内嵌，也视为有内容。
  /// 如果纯文本 trim 后为空，则视为空白文档。
  bool _hasActualContent(String deltaJson) {
    if (deltaJson.isEmpty) return false;

    try {
      // Quill Delta JSON 根结构是 List，不是 Map
      final ops = jsonDecode(deltaJson) as List<dynamic>;
      if (ops.isEmpty) return false;

      // 提取所有 insert 操作中的文本内容，同时检查是否有图片等非文本嵌入
      final buffer = StringBuffer();
      var hasNonTextContent = false;
      for (final op in ops) {
        if (op is Map) {
          final insert = op['insert'];
          if (insert is String) {
            buffer.write(insert);
          } else if (insert is Map) {
            // Image or other embed types
            // (e.g. {"image": "data:..."} or {"video": "..."})
            if (insert.containsKey('image') || insert.containsKey('video')) {
              hasNonTextContent = true;
            }
          }
        }
      }

      // 有图片等非文本内容，或有文本内容
      if (hasNonTextContent) return true;
      return buffer.toString().trim().isNotEmpty;
    } on Exception {
      return false;
    }
  }

  /// Notify Android MediaStore to scan the newly saved file so it appears in
  /// the gallery.
  ///
  /// On Android 10+ (API 29+), files saved via path_provider may not
  /// immediately appear in the Photos app. This method triggers a media scan
  /// using media_scanner.
  Future<void> _notifyMediaStore(String filePath) async {
    try {
      await MediaScanner.loadMedia(path: filePath);
      debugPrint('MediaStore scanned: $filePath');
    } on Object catch (e) {
      debugPrint('MediaStore notification failed for $filePath: $e');
    }
  }

  Future<void> _pickCoverImage() async {
    final fileSelectionService = ref.read(fileSelectionServiceProvider);
    final result = await fileSelectionService.pickImageFile();
    if (result != null) {
      final (bytes, _) = result;
      if (mounted) {
        setState(() {
          _customCoverBytes = bytes;
        });
      }
    }
  }

  /// 显示错误提示
  ///
  /// 参数：[message] - 错误消息内容
  void _showError(String message) {
    if (!mounted) return;
    final tokens = NeumorphicTokens.ofContext(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            NeumorphicIcon(
              StrawIcons.error,
              size: 20,
              color: tokens.surface,
            ),
            const SizedBox(width: 8),
            Flexible(child: Text(message)),
          ],
        ),
        backgroundColor: tokens.error,
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// 显示成功提示
  ///
  /// 参数：[message] - 成功消息内容
  void _showSuccess(String message) {
    if (!mounted) return;
    final tokens = NeumorphicTokens.ofContext(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            NeumorphicIcon(
              StrawIcons.check,
              size: 20,
              color: tokens.surface,
            ),
            const SizedBox(width: 8),
            Flexible(child: Text(message)),
          ],
        ),
        backgroundColor: tokens.success,
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isLoading,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _isLoading) _handleCancel();
      },
      child: widget._mobile ? _buildMobile(context) : _buildDesktop(context),
    );
  }

  Widget _buildDesktop(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = NeumorphicTokens.ofContext(context);

    // 如果已发布成功，显示密钥展示界面
    if (_published != null) {
      return _buildKeyDisplayDialog();
    }

    // 否则显示元信息表单界面
    return Dialog(
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusXLarge),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: min(520, MediaQuery.sizeOf(context).width * 0.9),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 标题
              Row(
                children: [
                  NeumorphicIcon(
                    StrawIcons.publish,
                    size: 22,
                    color: tokens.inkPrimary,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '发布知识卡片',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: tokens.spaceMd),
              Flexible(
                child: AbsorbPointer(
                  absorbing: _isLoading,
                  child: _buildFormContent(l10n),
                ),
              ),
              SizedBox(height: tokens.spaceMd),
              // 操作按钮
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  NeumorphicButton(
                    label: l10n.cancel,
                    onPressed:
                        (_isCancelling || _committing) ? null : _handleCancel,
                  ),
                  const SizedBox(width: 12),
                  NeumorphicButton(
                    label: _isLoading
                        ? (_isCancelling
                            ? '取消中...'
                            : _encryptProgress > 0
                                ? '${(_encryptProgress * 100).toInt()}%'
                                : '加密中...')
                        : '生成并加密',
                    style: NeumorphicButtonStyle.primary,
                    icon: _isLoading ? null : StrawIcons.publish,
                    onPressed: _isLoading ? null : _handlePublish,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Builds the shared form content used by both desktop Dialog and mobile
  /// full-screen versions.
  Widget _buildFormContent(AppLocalizations l10n) {
    final tokens = NeumorphicTokens.ofContext(context);
    final pickedFile = ref.watch(pickedFileProvider);

    return SingleChildScrollView(
      // 水平 padding 为凹陷软槽的两侧外阴影留出完整渐变空间，
      // 阴影作用范围 ≈ offset(4) + blur(8) ≈ 12px，需全部容纳以避免截断
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ===== 内容来源选择（仅从编辑器进入时显示） =====
          if (!_isContentSourceLocked) ...[
            Text(
              l10n.contentSourceLabel,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
            SizedBox(height: tokens.spaceXs),
            SegmentedButton<ContentSourceMode>(
              segments: [
                ButtonSegment<ContentSourceMode>(
                  value: ContentSourceMode.editor,
                  label: Text(l10n.editorContentLabel),
                  icon: NeumorphicIcon(
                    StrawIcons.editNote,
                    size: 18,
                    color: tokens.textSecondary,
                  ),
                ),
                ButtonSegment<ContentSourceMode>(
                  value: ContentSourceMode.fileUpload,
                  label: Text(l10n.fileUploadLabel),
                  icon: NeumorphicIcon(
                    StrawIcons.uploadFile,
                    size: 18,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
              selected: {_contentSourceMode},
              onSelectionChanged: (selection) {
                final mode = selection.first;
                setState(() {
                  _contentSourceMode = mode;
                  if (mode == ContentSourceMode.editor) {
                    // 切换回编辑器模式时，清空已选文件
                    ref.read(pickedFileProvider.notifier).clear();
                  } else {
                    // 切换到文件上传模式时，强制导出格式为 .straw
                    _exportFormat = 'straw';
                  }
                });
                if (mode == ContentSourceMode.editor) {
                  // 恢复编辑器标题
                  final editorContent = ref.read(editorContentProvider);
                  final firstLine = _extractFirstLine(editorContent);
                  if (firstLine.isNotEmpty) {
                    _metaFormKey.currentState?.updateTitle(firstLine);
                  }
                }
              },
            ),
          ],

          // 文件选择区域（仅文件上传模式显示）
          if (_contentSourceMode == ContentSourceMode.fileUpload) ...[
            SizedBox(height: tokens.spaceSm),
            _buildFilePickerArea(pickedFile),
          ],

          SizedBox(height: tokens.spaceSm),
          Divider(height: 1, color: tokens.divider),
          SizedBox(height: tokens.spaceSm),

          // 使用 MetaForm 组件替换内联表单代码
          MetaForm(
            key: _metaFormKey,
            // 表单变化回调（当前无需特殊处理）
            onChanged: () {},
          ),
          SizedBox(height: tokens.spaceSm),
          Divider(height: 1, color: tokens.divider),
          SizedBox(height: tokens.spaceSm),

          // 加密模式选择
          Text(
            l10n.encryptionModeLabel,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: tokens.textPrimary,
            ),
          ),
          RadioListTile<String>(
            title: Text(
              l10n.randomKeyMode,
              style: TextStyle(color: tokens.textPrimary),
            ),
            subtitle: Text(
              l10n.randomKeyModeDesc,
              style: TextStyle(fontSize: 12, color: tokens.textSecondary),
            ),
            value: 'random',
            groupValue: _encryptionMode,
            onChanged: (value) =>
                setState(() => _encryptionMode = value ?? 'random'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            activeColor: tokens.inkPrimary,
          ),
          RadioListTile<String>(
            title: Text(
              l10n.negotiatedKeyMode,
              style: TextStyle(color: tokens.textPrimary),
            ),
            subtitle: Text(
              l10n.negotiatedKeyModeDesc,
              style: TextStyle(fontSize: 12, color: tokens.textSecondary),
            ),
            value: 'negotiated',
            groupValue: _encryptionMode,
            onChanged: (value) =>
                setState(() => _encryptionMode = value ?? 'random'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            activeColor: tokens.inkPrimary,
          ),

          // 协商密钥模式：显示暗号输入组件
          if (_encryptionMode == 'negotiated') ...[
            SizedBox(height: tokens.spaceSm),
            PassphraseInput(key: _passphraseInputKey),
            SizedBox(height: tokens.spaceSm),
            Divider(height: 1, color: tokens.divider),
          ] else ...[
            SizedBox(height: tokens.spaceSm),
            Divider(height: 1, color: tokens.divider),
          ],

          SizedBox(height: tokens.spaceSm),
          // Export format selection
          // 文件上传模式下只能选择 .straw，隐藏格式选择
          if (!kIsWeb && _contentSourceMode == ContentSourceMode.editor) ...[
            Text(
              '导出格式：',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
            RadioListTile<String>(
              title: Text(
                '.straw 文件',
                style: TextStyle(color: tokens.textPrimary),
              ),
              subtitle: Text(
                '标准加密知识卡片文件，适合桌面端',
                style: TextStyle(fontSize: 12, color: tokens.textSecondary),
              ),
              value: 'straw',
              groupValue: _exportFormat,
              onChanged: (value) =>
                  setState(() => _exportFormat = value ?? 'straw'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              dense: true,
              activeColor: tokens.inkPrimary,
            ),
            RadioListTile<String>(
              title: Text(
                '.png 图片',
                style: TextStyle(color: tokens.textPrimary),
              ),
              subtitle: Text(
                '封面图内嵌加密数据，适合移动端分享',
                style: TextStyle(fontSize: 12, color: tokens.textSecondary),
              ),
              value: 'png',
              groupValue: _exportFormat,
              onChanged: (value) =>
                  setState(() => _exportFormat = value ?? 'straw'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              dense: true,
              activeColor: tokens.inkPrimary,
            ),
          ],

          // 文件上传模式下显示固定格式提示
          if (!kIsWeb &&
              _contentSourceMode == ContentSourceMode.fileUpload) ...[
            Text(
              '导出格式：',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
            ListTile(
              leading: NeumorphicIcon(
                StrawIcons.document,
                size: 20,
                color: tokens.textSecondary,
              ),
              title: Text(
                '.straw 文件',
                style: TextStyle(color: tokens.textPrimary),
              ),
              subtitle: Text(
                '文件加密模式仅支持 .straw 格式',
                style: TextStyle(fontSize: 12, color: tokens.textSecondary),
              ),
              contentPadding: EdgeInsets.zero,
              dense: true,
            ),
          ],

          if (_effectiveExportFormat == 'png') ...[
            SizedBox(height: tokens.spaceSm),
            Divider(height: 1, color: tokens.divider),
            SizedBox(height: tokens.spaceXs),
            Text(
              '封面图片：',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
            SizedBox(height: tokens.spaceXs),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ChoiceChip(
                  label: const Text('使用元信息生成'),
                  selected: _customCoverBytes == null,
                  onSelected: (_) => setState(() => _customCoverBytes = null),
                  backgroundColor: tokens.surface,
                  side: BorderSide(color: tokens.surfaceAlt),
                  labelStyle: TextStyle(color: tokens.textPrimary),
                  selectedColor: tokens.inkWash,
                ),
                SizedBox(height: tokens.spaceXs),
                ChoiceChip(
                  label: const Text('上传自定义图片'),
                  selected: _customCoverBytes != null,
                  onSelected: (_) => _pickCoverImage(),
                  backgroundColor: tokens.surface,
                  side: BorderSide(color: tokens.surfaceAlt),
                  labelStyle: TextStyle(color: tokens.textPrimary),
                  selectedColor: tokens.inkWash,
                ),
              ],
            ),
            if (_customCoverBytes != null) ...[
              SizedBox(height: tokens.spaceSm),
              NeumorphicContainer(
                shape: NeumorphicShape.flat,
                borderRadius: tokens.radiusSmall,
                padding: EdgeInsets.zero,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(tokens.radiusSmall),
                  child: SizedBox(
                    height: 120,
                    width: double.infinity,
                    child: Image.memory(
                      _customCoverBytes!,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ],
          ],
          SizedBox(height: tokens.spaceSm),
          Divider(height: 1, color: tokens.divider),
          // 导出密钥文件选项（仅随机密钥模式下可用）
          if (_encryptionMode == 'random')
            CheckboxListTile(
              title: Text(
                '导出 .key 文件',
                style: TextStyle(color: tokens.textPrimary),
              ),
              subtitle: Text(
                '密钥文件可单独保存和传输，建议与 .straw 文件分开保管',
                style: TextStyle(fontSize: 12, color: tokens.textSecondary),
              ),
              value: _exportKeyFile,
              onChanged: (value) =>
                  setState(() => _exportKeyFile = value ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              activeColor: tokens.inkPrimary,
              checkColor: tokens.surface,
            ),
        ],
      ),
    );
  }

  /// 构建文件选择区域
  Widget _buildFilePickerArea(PickedFileInfo? pickedFile) {
    final tokens = NeumorphicTokens.ofContext(context);

    if (pickedFile != null) {
      // 已选择文件 - 显示文件信息
      final warning = _getFileSizeWarning(pickedFile.fileSize);

      return NeumorphicContainer(
        shape: NeumorphicShape.flat,
        borderRadius: tokens.radiusSmall,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                NeumorphicIcon(
                  StrawIcons.document,
                  size: 20,
                  color: tokens.inkPrimary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    pickedFile.fileName,
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      color: tokens.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                NeumorphicIconButton(
                  icon: StrawIcons.close,
                  size: 32,
                  iconSize: 16,
                  onPressed: () {
                    ref.read(pickedFileProvider.notifier).clear();
                    // 清空标题
                    _metaFormKey.currentState?.updateTitle('');
                  },
                  tooltip: '移除文件',
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '大小：${_formatFileSize(pickedFile.fileSize)}',
              style: TextStyle(fontSize: 12, color: tokens.textSecondary),
            ),
            if (warning != null) ...[
              const SizedBox(height: 6),
              _buildFileSizeWarningChip(warning),
            ],
          ],
        ),
      );
    }

    // 未选择文件 - 显示选择按钮/拖放区
    final isDesktop = !kIsWeb &&
        defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS;

    final filePickerArea = InkWell(
      onTap: _pickFile,
      borderRadius: BorderRadius.circular(tokens.radiusSmall),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(tokens.radiusSmall),
          border: Border.all(
            color: _isDragging ? tokens.inkSecondary : tokens.divider,
            width: _isDragging ? 1.5 : 1,
          ),
        ),
        child: NeumorphicContainer(
          shape: _isDragging ? NeumorphicShape.concave : NeumorphicShape.flat,
          borderRadius: tokens.radiusSmall,
          color: _isDragging
              ? tokens.inkWash.withValues(alpha: 0.08)
              : tokens.surface,
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          child: Column(
            children: [
              NeumorphicIcon(
                _isDragging ? StrawIcons.fileDownload : StrawIcons.cloudUpload,
                size: 36,
                color: _isDragging ? tokens.inkPrimary : tokens.textSecondary,
              ),
              const SizedBox(height: 8),
              Text(
                _isDragging ? '释放以添加文件' : '点击选择文件 或 拖拽文件到此处',
                style: TextStyle(
                  fontSize: 14,
                  color: _isDragging ? tokens.inkPrimary : tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '支持任意类型文件',
                style: TextStyle(fontSize: 12, color: tokens.textHint),
              ),
            ],
          ),
        ),
      ),
    );

    if (isDesktop) {
      return DropTarget(
        onDragEntered: (details) {
          setState(() => _isDragging = true);
        },
        onDragExited: (details) {
          setState(() => _isDragging = false);
        },
        onDragDone: (details) async {
          setState(() => _isDragging = false);
          if (details.files.isNotEmpty) {
            final droppedFile = details.files.first;
            await _acceptFile(droppedFile.name, droppedFile.path, null);
          }
        },
        child: filePickerArea,
      );
    }

    return filePickerArea;
  }

  /// 构建文件大小警告提示芯片
  Widget _buildFileSizeWarningChip(_FileSizeWarning warning) {
    final tokens = NeumorphicTokens.ofContext(context);
    final colors = {
      _FileSizeWarningLevel.hint: tokens.inkSecondary,
      _FileSizeWarningLevel.warning: tokens.warning,
      _FileSizeWarningLevel.strongWarning: tokens.warning,
      _FileSizeWarningLevel.severe: tokens.error,
    };
    final icons = {
      _FileSizeWarningLevel.hint: StrawIcons.info,
      _FileSizeWarningLevel.warning: StrawIcons.warning,
      _FileSizeWarningLevel.strongWarning: StrawIcons.error,
      _FileSizeWarningLevel.severe: StrawIcons.error,
    };

    final color = colors[warning.level]!;
    final icon = icons[warning.level]!;

    return NeumorphicContainer(
      shape: NeumorphicShape.flat,
      borderRadius: tokens.radiusSmall,
      color: color.withValues(alpha: 0.08),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          NeumorphicIcon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              warning.message,
              style: TextStyle(fontSize: 11, color: color),
            ),
          ),
        ],
      ),
    );
  }

  /// 从编辑器内容中提取首行文本
  String _extractFirstLine(String deltaJson) {
    if (deltaJson.isEmpty) return '';
    try {
      final ops = jsonDecode(deltaJson) as List<dynamic>;
      final buffer = StringBuffer();
      for (final op in ops) {
        if (op is Map) {
          final insert = op['insert'];
          if (insert is String) {
            buffer.write(insert);
          }
        }
        // 首行判断：遇到换行就停止
        final text = buffer.toString();
        final newlineIndex = text.indexOf('\n');
        if (newlineIndex >= 0) {
          return text.substring(0, newlineIndex).trim();
        }
      }
      return buffer.toString().trim();
    } on Exception {
      return '';
    }
  }

  Widget _buildPublicationResult() {
    final result = _published!;
    final l10n = AppLocalizations.of(context)!;
    final tokens = NeumorphicTokens.ofContext(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.filePathLabel,
          style: TextStyle(color: tokens.textSecondary, fontSize: 13),
        ),
        Text(
          result.path,
          style: TextStyle(fontSize: 12, color: tokens.textHint),
        ),
        SizedBox(height: tokens.spaceMd),
        if (result.keyExport == KeyExport.saved)
          Text(l10n.keyExportSaved)
        else if (result.keyExport == KeyExport.cancelled)
          Text(l10n.keyExportCancelled)
        else if (result.keyExport == KeyExport.failed)
          Text(l10n.keyExportFailed, style: TextStyle(color: tokens.error)),
        PublishSecurityNotices(
          exportFormat: _effectiveExportFormat,
          isNegotiated: result.keyBase64 == null,
          keyBase64: result.keyBase64,
        ),
      ],
    );
  }

  /// 桌面端的发布结果对话框。
  Widget _buildKeyDisplayDialog() {
    final l10n = AppLocalizations.of(context)!;
    final tokens = NeumorphicTokens.ofContext(context);

    return Dialog(
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusXLarge),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 标题
              Row(
                children: [
                  NeumorphicIcon(
                    StrawIcons.check,
                    size: 22,
                    color: tokens.success,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      l10n.publishSuccessTitle,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: tokens.spaceMd),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 成功提示
                      Text(
                        l10n.publishSuccessMessage,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: tokens.textPrimary,
                        ),
                      ),
                      SizedBox(height: tokens.spaceMd),

                      _buildPublicationResult(),
                    ],
                  ),
                ),
              ),
              SizedBox(height: tokens.spaceMd),
              // 操作按钮
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  NeumorphicButton(
                    label: l10n.done,
                    style: NeumorphicButtonStyle.primary,
                    icon: StrawIcons.check,
                    onPressed: () {
                      Navigator.of(context).pop(); // 关闭 PublishDialog
                      // 使用 context.go 返回首页，避免 Navigator.pop 的问题
                      context.go('/');
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobile(BuildContext context) {
    final tokens = NeumorphicTokens.ofContext(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    if (_published != null) {
      return _buildKeyDisplayScreen();
    }

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: Text(
          '发布知识卡片',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: tokens.textPrimary,
          ),
        ),
        leading: NeumorphicIconButton(
          icon: StrawIcons.close,
          size: 40,
          onPressed: (_isCancelling || _committing) ? null : _handleCancel,
          tooltip: '取消',
        ),
      ),
      body: Column(
        children: [
          // Scrollable form content
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(
                left: tokens.spaceMd,
                right: tokens.spaceMd,
                top: tokens.spaceMd,
                bottom: tokens.spaceMd,
              ),
              child: AbsorbPointer(
                absorbing: _isLoading,
                child: _buildMobileFormContent(),
              ),
            ),
          ),
          // Fixed bottom action bar
          NeumorphicContainer(
            shape: NeumorphicShape.flat,
            borderRadius: 0,
            padding: EdgeInsets.only(
              left: tokens.spaceMd,
              right: tokens.spaceMd,
              top: tokens.spaceSm,
              bottom: tokens.spaceSm + (bottomInset > 0 ? tokens.spaceSm : 0),
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: _isLoading
                    ? Row(
                        children: [
                          Expanded(
                            child: NeumorphicButton(
                              label: _isCancelling
                                  ? '取消中...'
                                  : _encryptProgress > 0
                                      ? '${(_encryptProgress * 100).toInt()}%'
                                      : '加密中...',
                              style: NeumorphicButtonStyle.primary,
                              expanded: true,
                            ),
                          ),
                          const SizedBox(width: 12),
                          NeumorphicButton(
                            label: '取消',
                            onPressed: (_isCancelling || _committing)
                                ? null
                                : _handleCancel,
                          ),
                        ],
                      )
                    : NeumorphicButton(
                        label: '生成并加密',
                        style: NeumorphicButtonStyle.primary,
                        icon: StrawIcons.publish,
                        expanded: true,
                        onPressed: _handlePublish,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileFormContent() {
    final l10n = AppLocalizations.of(context)!;
    final tokens = NeumorphicTokens.ofContext(context);
    final pickedFile = ref.watch(pickedFileProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ===== 内容来源选择（仅从编辑器进入时显示） =====
        if (!_isContentSourceLocked) ...[
          Text(
            l10n.contentSourceLabel,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: tokens.textPrimary,
            ),
          ),
          SizedBox(height: tokens.spaceXs),
          SegmentedButton<ContentSourceMode>(
            segments: [
              ButtonSegment<ContentSourceMode>(
                value: ContentSourceMode.editor,
                label: Text(l10n.editorContentLabel),
                icon: NeumorphicIcon(
                  StrawIcons.editNote,
                  size: 18,
                  color: tokens.textSecondary,
                ),
              ),
              ButtonSegment<ContentSourceMode>(
                value: ContentSourceMode.fileUpload,
                label: Text(l10n.fileUploadLabel),
                icon: NeumorphicIcon(
                  StrawIcons.uploadFile,
                  size: 18,
                  color: tokens.textSecondary,
                ),
              ),
            ],
            selected: {_contentSourceMode},
            onSelectionChanged: (selection) {
              final mode = selection.first;
              setState(() {
                _contentSourceMode = mode;
                if (mode == ContentSourceMode.editor) {
                  ref.read(pickedFileProvider.notifier).clear();
                } else {
                  _exportFormat = 'straw';
                }
              });
              if (mode == ContentSourceMode.editor) {
                final editorContent = ref.read(editorContentProvider);
                final firstLine = _extractFirstLine(editorContent);
                if (firstLine.isNotEmpty) {
                  _metaFormKey.currentState?.updateTitle(firstLine);
                }
              }
            },
          ),
        ],

        // 文件选择区域（仅文件上传模式显示）
        if (_contentSourceMode == ContentSourceMode.fileUpload) ...[
          SizedBox(height: tokens.spaceSm),
          _buildMobileFilePickerArea(pickedFile),
        ],

        SizedBox(height: tokens.spaceMd),
        Divider(height: 1, color: tokens.divider),
        SizedBox(height: tokens.spaceSm),

        MetaForm(key: _metaFormKey, onChanged: () {}),
        SizedBox(height: tokens.spaceMd),
        Divider(height: 1, color: tokens.divider),
        SizedBox(height: tokens.spaceSm),

        // Encryption mode selection
        Text(
          l10n.encryptionModeLabel,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: tokens.textPrimary,
          ),
        ),
        RadioListTile<String>(
          title: Text(
            l10n.randomKeyMode,
            style: TextStyle(color: tokens.textPrimary),
          ),
          subtitle: Text(
            l10n.randomKeyModeDesc,
            style: TextStyle(fontSize: 12, color: tokens.textSecondary),
          ),
          value: 'random',
          groupValue: _encryptionMode,
          onChanged: (value) =>
              setState(() => _encryptionMode = value ?? 'random'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          visualDensity: VisualDensity.compact,
          activeColor: tokens.inkPrimary,
        ),
        RadioListTile<String>(
          title: Text(
            l10n.negotiatedKeyMode,
            style: TextStyle(color: tokens.textPrimary),
          ),
          subtitle: Text(
            l10n.negotiatedKeyModeDesc,
            style: TextStyle(fontSize: 12, color: tokens.textSecondary),
          ),
          value: 'negotiated',
          groupValue: _encryptionMode,
          onChanged: (value) =>
              setState(() => _encryptionMode = value ?? 'random'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          visualDensity: VisualDensity.compact,
          activeColor: tokens.inkPrimary,
        ),

        if (_encryptionMode == 'negotiated') ...[
          SizedBox(height: tokens.spaceSm),
          PassphraseInput(key: _passphraseInputKey),
          SizedBox(height: tokens.spaceSm),
          Divider(height: 1, color: tokens.divider),
        ] else ...[
          SizedBox(height: tokens.spaceSm),
          Divider(height: 1, color: tokens.divider),
        ],

        SizedBox(height: tokens.spaceSm),
        // Export format selection
        // 文件上传模式下只能选择 .straw
        if (!kIsWeb && _contentSourceMode == ContentSourceMode.editor) ...[
          Text(
            '导出格式：',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: tokens.textPrimary,
            ),
          ),
          RadioListTile<String>(
            title: Text(
              '.straw 文件',
              style: TextStyle(color: tokens.textPrimary),
            ),
            subtitle: Text(
              '标准加密知识卡片文件，适合桌面端',
              style: TextStyle(fontSize: 12, color: tokens.textSecondary),
            ),
            value: 'straw',
            groupValue: _exportFormat,
            onChanged: (value) =>
                setState(() => _exportFormat = value ?? 'straw'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            visualDensity: VisualDensity.compact,
            activeColor: tokens.inkPrimary,
          ),
          RadioListTile<String>(
            title: Text(
              '.png 图片',
              style: TextStyle(color: tokens.textPrimary),
            ),
            subtitle: Text(
              '封面图内嵌加密数据，适合移动端分享',
              style: TextStyle(fontSize: 12, color: tokens.textSecondary),
            ),
            value: 'png',
            groupValue: _exportFormat,
            onChanged: (value) =>
                setState(() => _exportFormat = value ?? 'straw'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            visualDensity: VisualDensity.compact,
            activeColor: tokens.inkPrimary,
          ),
        ],

        // 文件上传模式下显示固定格式提示
        if (!kIsWeb && _contentSourceMode == ContentSourceMode.fileUpload) ...[
          Text(
            '导出格式：',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: tokens.textPrimary,
            ),
          ),
          ListTile(
            leading: NeumorphicIcon(
              StrawIcons.document,
              size: 20,
              color: tokens.textSecondary,
            ),
            title: Text(
              '.straw 文件',
              style: TextStyle(color: tokens.textPrimary),
            ),
            subtitle: Text(
              '文件加密模式仅支持 .straw 格式',
              style: TextStyle(fontSize: 12, color: tokens.textSecondary),
            ),
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ],

        if (_effectiveExportFormat == 'png') ...[
          SizedBox(height: tokens.spaceSm),
          Divider(height: 1, color: tokens.divider),
          SizedBox(height: tokens.spaceXs),
          Text(
            '封面图片：',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: tokens.textPrimary,
            ),
          ),
          SizedBox(height: tokens.spaceXs),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ChoiceChip(
                label: const Text('使用元信息生成'),
                selected: _customCoverBytes == null,
                onSelected: (_) => setState(() => _customCoverBytes = null),
                backgroundColor: tokens.surface,
                side: BorderSide(color: tokens.surfaceAlt),
                labelStyle: TextStyle(color: tokens.textPrimary),
                selectedColor: tokens.inkWash,
              ),
              SizedBox(height: tokens.spaceSm),
              ChoiceChip(
                label: const Text('上传自定义图片'),
                selected: _customCoverBytes != null,
                onSelected: (_) => _pickCoverImage(),
                backgroundColor: tokens.surface,
                side: BorderSide(color: tokens.surfaceAlt),
                labelStyle: TextStyle(color: tokens.textPrimary),
                selectedColor: tokens.inkWash,
              ),
            ],
          ),
          if (_customCoverBytes != null) ...[
            SizedBox(height: tokens.spaceSm),
            NeumorphicContainer(
              shape: NeumorphicShape.flat,
              borderRadius: tokens.radiusSmall,
              padding: EdgeInsets.zero,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(tokens.radiusSmall),
                child: SizedBox(
                  height: 120,
                  width: double.infinity,
                  child: Image.memory(
                    _customCoverBytes!,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
          ],
        ],
        SizedBox(height: tokens.spaceMd),
        Divider(height: 1, color: tokens.divider),
        // Export key file option (only in random key mode)
        if (_encryptionMode == 'random')
          CheckboxListTile(
            title: Text(
              '导出 .key 文件',
              style: TextStyle(color: tokens.textPrimary),
            ),
            subtitle: Text(
              '密钥文件可单独保存和传输，建议与 .straw 文件分开保管',
              style: TextStyle(fontSize: 12, color: tokens.textSecondary),
            ),
            value: _exportKeyFile,
            onChanged: (value) =>
                setState(() => _exportKeyFile = value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            activeColor: tokens.inkPrimary,
            checkColor: tokens.surface,
          ),
      ],
    );
  }

  /// 构建移动端文件选择区域
  Widget _buildMobileFilePickerArea(PickedFileInfo? pickedFile) {
    final tokens = NeumorphicTokens.ofContext(context);

    if (pickedFile != null) {
      final warning = _getFileSizeWarning(pickedFile.fileSize);

      return NeumorphicContainer(
        shape: NeumorphicShape.flat,
        borderRadius: tokens.radiusSmall,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                NeumorphicIcon(
                  StrawIcons.document,
                  size: 20,
                  color: tokens.inkPrimary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    pickedFile.fileName,
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      color: tokens.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                NeumorphicIconButton(
                  icon: StrawIcons.close,
                  size: 32,
                  iconSize: 16,
                  onPressed: () {
                    ref.read(pickedFileProvider.notifier).clear();
                    _metaFormKey.currentState?.updateTitle('');
                  },
                  tooltip: '移除文件',
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '大小：${_formatFileSize(pickedFile.fileSize)}',
              style: TextStyle(fontSize: 12, color: tokens.textSecondary),
            ),
            if (warning != null) ...[
              const SizedBox(height: 6),
              _buildMobileFileSizeWarningChip(warning),
            ],
          ],
        ),
      );
    }

    return InkWell(
      onTap: _pickFile,
      borderRadius: BorderRadius.circular(tokens.radiusSmall),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(tokens.radiusSmall),
          border: Border.all(
            color: tokens.divider,
          ),
        ),
        child: NeumorphicContainer(
          shape: NeumorphicShape.flat,
          borderRadius: tokens.radiusSmall,
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          child: Column(
            children: [
              NeumorphicIcon(
                StrawIcons.cloudUpload,
                size: 36,
                color: tokens.textSecondary,
              ),
              const SizedBox(height: 8),
              Text(
                '点击选择文件',
                style: TextStyle(fontSize: 14, color: tokens.textSecondary),
              ),
              const SizedBox(height: 4),
              Text(
                '支持任意类型文件',
                style: TextStyle(fontSize: 12, color: tokens.textHint),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 构建移动端文件大小警告提示芯片
  Widget _buildMobileFileSizeWarningChip(_FileSizeWarning warning) {
    final tokens = NeumorphicTokens.ofContext(context);
    final colors = {
      _FileSizeWarningLevel.hint: tokens.inkSecondary,
      _FileSizeWarningLevel.warning: tokens.warning,
      _FileSizeWarningLevel.strongWarning: tokens.warning,
      _FileSizeWarningLevel.severe: tokens.error,
    };
    final icons = {
      _FileSizeWarningLevel.hint: StrawIcons.info,
      _FileSizeWarningLevel.warning: StrawIcons.warning,
      _FileSizeWarningLevel.strongWarning: StrawIcons.error,
      _FileSizeWarningLevel.severe: StrawIcons.error,
    };

    final color = colors[warning.level]!;
    final icon = icons[warning.level]!;

    return NeumorphicContainer(
      shape: NeumorphicShape.flat,
      borderRadius: tokens.radiusSmall,
      color: color.withValues(alpha: 0.08),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          NeumorphicIcon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              warning.message,
              style: TextStyle(fontSize: 11, color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKeyDisplayScreen() {
    final l10n = AppLocalizations.of(context)!;
    final tokens = NeumorphicTokens.ofContext(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.publishSuccessTitle,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: tokens.textPrimary,
          ),
        ),
        leading: const SizedBox.shrink(),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(tokens.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      NeumorphicIcon(
                        StrawIcons.check,
                        size: 22,
                        color: tokens.success,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          l10n.publishSuccessMessage,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.spaceMd),
                  _buildPublicationResult(),
                ],
              ),
            ),
          ),
          // Bottom action button
          NeumorphicContainer(
            shape: NeumorphicShape.flat,
            borderRadius: 0,
            padding: EdgeInsets.only(
              left: tokens.spaceMd,
              right: tokens.spaceMd,
              top: tokens.spaceSm,
              bottom: tokens.spaceSm + bottomInset,
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: NeumorphicButton(
                  label: l10n.done,
                  style: NeumorphicButtonStyle.primary,
                  icon: StrawIcons.check,
                  expanded: true,
                  onPressed: () {
                    Navigator.of(context).pop();
                    context.go('/');
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 文件大小警告级别
enum _FileSizeWarningLevel {
  /// 提示（10-50MB）
  hint,

  /// 警告（50-200MB）
  warning,

  /// 强烈警告（200MB-1GB）
  strongWarning,

  /// 严重警告（>= 1GB）
  severe,
}

/// 文件大小警告信息
class _FileSizeWarning {
  const _FileSizeWarning({required this.level, required this.message});

  final _FileSizeWarningLevel level;
  final String message;
}
