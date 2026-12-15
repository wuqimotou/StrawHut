import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:strawhut/app/neumorphic_tokens.dart';
import 'package:strawhut/core/crypto/crypto_constants.dart';
import 'package:strawhut/core/crypto/crypto_models/encrypt_result.dart';
import 'package:strawhut/core/errors/crypto_exception.dart';
import 'package:strawhut/core/file_io/card_decryption.dart';
import 'package:strawhut/core/utils/cancellation_token.dart';
import 'package:strawhut/core/utils/memory_utils.dart';
import 'package:strawhut/core/utils/temp_file_manager.dart';
import 'package:strawhut/data/models/card_meta.dart';
import 'package:strawhut/data/models/parsed_straw_file.dart';
import 'package:strawhut/data/models/straw_file.dart';
import 'package:strawhut/l10n/l10n.dart';
import 'package:strawhut/presentation/dialogs/decrypt_dialog/widgets/key_file_upload.dart';
import 'package:strawhut/presentation/dialogs/decrypt_dialog/widgets/key_input.dart';
import 'package:strawhut/presentation/dialogs/decrypt_dialog/widgets/passphrase_decrypt_input.dart';
import 'package:strawhut/presentation/dialogs/passphrase_vault_dialog/add_passphrase_dialog.dart';
import 'package:strawhut/presentation/providers/crypto_provider.dart';
import 'package:strawhut/presentation/providers/passphrase_vault_provider.dart';
import 'package:strawhut/presentation/widgets/neumorphic_button.dart';
import 'package:strawhut/presentation/widgets/neumorphic_container.dart';
import 'package:strawhut/presentation/widgets/neumorphic_icon.dart';

/// 根据 CryptoException 的 code 精准映射错误提示
///
/// 每个错误码对应独立的用户友好提示，便于精确定位问题。
String _mapCryptoExceptionToMessage(
  CryptoException e,
  AppLocalizations l10n, {
  required bool isPassphraseMode,
}) {
  switch (e.code) {
    // GCM 认证标签校验失败 = 密钥/暗号不匹配
    case 'CHUNK_DECRYPTION_FAILED':
      return isPassphraseMode ? l10n.wrongPassphrase : l10n.wrongKey;
    // 文件相关问题
    case 'FILE_NOT_FOUND':
      return l10n.errFileNotFound;
    case 'INVALID_FILE_FORMAT':
      return l10n.errInvalidFileFormat;
    case 'EMPTY_CHUNKS':
      return l10n.errEmptyChunks;
    case 'METADATA_TRUNCATED':
      return l10n.errMetadataTruncated;
    case 'FIRST_CHUNK_TOO_SMALL':
      return l10n.errFirstChunkTooSmall;
    case 'INVALID_SALT_LENGTH':
      return l10n.errInvalidSaltLength;
    case 'DECRYPT_STREAM_FAILED':
      return l10n.errDecryptStreamFailed;
    case 'METADATA_TOO_LARGE':
      return l10n.errMetadataTooLarge;
    case 'CHUNK_SIZE_TOO_SMALL':
      return l10n.errChunkSizeTooSmall;
    // 密钥派生相关
    case 'KEY_DERIVATION_FAILED':
      return l10n.errKeyDerivationFailed;
    case 'INVALID_KEY_LENGTH':
      return l10n.errInvalidKeyLength;
    // 未知错误
    default:
      return l10n.errUnknown;
  }
}

/// 解密对话框
///
/// 知识卡片解密的弹窗界面，支持两种解密方式：
/// - 随机密钥模式：手动输入 Base64 密钥字符串或上传 .key 密钥文件
/// - 协商密钥模式：输入暗号（passphrase）派生密钥解密
///
/// 架构位置：应用层（Presentation Layer）→ 对话框
/// 弹出方式：从 ReaderScreen 自动弹出或手动调用
///
/// 对话框结构：
/// - 标题："解密知识卡片"
/// - 卡片元数据预览（标题、描述、发布者）
/// - 随机密钥模式：
///   - KeyInput：手动输入密钥字符串
///   - KeyFileUpload：上传 .key 文件获取密钥
/// - 协商密钥模式：
///   - PassphraseDecryptInput：输入暗号
/// - 底部按钮："取消"、"解密"
///
/// 完整解密流程：
/// 1. 展示当前卡片的元数据预览
/// 2. 根据加密模式显示不同输入区域
/// 4. 调用 decryptCard 统一处理内存与路径解密、校验和失败清理
/// 5. 调用 IntegrityService.verifyIntegrity() 校验完整性
/// 6. 解密成功 → 关闭对话框，调用 onDecryptSuccess 回调（传入 DecryptResult）
/// 7. 解密失败 → 显示错误提示
///
/// 使用示例：
/// ```dart
/// await DecryptDialog.show(
///   context,
///   strawFile: strawFile,
///   parsedFile: parsedFile,
///   onDecryptSuccess: (result) {
///     // 处理解密结果（包含 PayloadMetadata + payloadBytes）
///     Navigator.push(context, ...);
///   },
/// );
/// ```
class DecryptDialog extends ConsumerStatefulWidget {
  /// 创建解密对话框实例
  ///
  /// 参数：
  /// - [strawFile] - 要解密的 .straw 文件对象，必填
  /// - [parsedFile] - 解析后的 .straw 文件对象（包含分块数据），必填
  /// - [onDecryptSuccess] - 解密成功后的回调函数，
  ///   参数为解密结果（包含 PayloadMetadata 和 payloadBytes）
  /// - [strawFilePath] - .straw 文件路径，用于流式解密大文件，可选
  const DecryptDialog({
    required this.strawFile,
    required this.parsedFile,
    required this.onDecryptSuccess,
    super.key,
    this.strawFilePath,
    this.scrollController,
  });

  final ScrollController? scrollController;

  /// 要解密的 .straw 文件对象（JSON Header 部分）
  final StrawFile strawFile;

  /// 解析后的 .straw 文件对象（包含分块数据）
  final ParsedStrawFile parsedFile;

  /// 解密成功回调
  ///
  /// 解密和完整性校验全部通过后触发。
  /// 参数为解密结果，包含载荷元数据和解密后的字节。
  final void Function(DecryptResult result) onDecryptSuccess;

  /// .straw 文件路径，用于流式解密大文件
  ///
  /// 只读头的 .straw 路径或大于 10 MiB 的路径卡片使用流式解密。
  /// 路径不可用时（如 Android Intent 接收的字节数据），使用内存解密。
  final String? strawFilePath;

  /// 弹出解密对话框
  ///
  /// 便捷静态方法，简化对话框的弹出调用。
  ///
  /// 参数：
  /// - [context] - BuildContext 对象
  /// - [strawFile] - 要解密的 .straw 文件对象
  /// - [parsedFile] - 解析后的 .straw 文件对象（包含分块数据）
  /// - [onDecryptSuccess] - 解密成功后的回调函数
  /// - [strawFilePath] - .straw 文件路径，用于流式解密大文件，可选
  static Future<void> show(
    BuildContext context, {
    required StrawFile strawFile,
    required ParsedStrawFile parsedFile,
    required void Function(DecryptResult result) onDecryptSuccess,
    String? strawFilePath,
  }) {
    // On Android, use bottom sheet for better mobile UX
    if (defaultTargetPlatform == TargetPlatform.android) {
      return showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        isDismissible: false,
        enableDrag: false,
        useSafeArea: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (context) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.95,
          builder: (context, scrollController) => DecryptDialog(
            scrollController: scrollController,
            strawFile: strawFile,
            parsedFile: parsedFile,
            onDecryptSuccess: onDecryptSuccess,
            strawFilePath: strawFilePath,
          ),
        ),
      );
    }
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => DecryptDialog(
        strawFile: strawFile,
        parsedFile: parsedFile,
        onDecryptSuccess: onDecryptSuccess,
        strawFilePath: strawFilePath,
      ),
    );
  }

  @override
  ConsumerState<DecryptDialog> createState() => _DecryptDialogState();
}

/// DecryptDialog 的内部状态管理类
///
/// 负责管理解密流程的所有状态和业务逻辑：
/// - 密钥输入状态（手动输入和 .key 文件上传）
/// - 暗号输入状态（协商密钥模式）
/// - 解密流程控制（loading、error）
/// - 调用 CryptoService 和 IntegrityService
/// - 敏感数据清理
class _DecryptDialogState extends ConsumerState<DecryptDialog> {
  /// 密钥输入组件的全局 Key，用于访问其方法
  final _keyInputKey = GlobalKey<KeyInputState>();

  /// 暗号输入组件的全局 Key，用于访问其方法
  final _passphraseInputKey = GlobalKey<PassphraseDecryptInputState>();

  /// 加载状态（解密进行中）
  bool _isLoading = false;

  bool _isCancelling = false;

  CancellationToken? _cancellationToken;

  /// 解密进度（0.0 ~ 1.0），仅当 _isLoading 为 true 时有意义
  double _decryptProgress = 0;

  /// 进度回调 throttle：上一次 setState 时间，避免每块都触发 UI 重绘
  DateTime? _lastProgressUpdateTime;

  /// 节流式更新进度：每 100ms 或进度到达阶段边界时刷新 UI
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
        _decryptProgress = progress;
      });
    }
  }

  /// 错误消息
  String? _errorMessage;

  /// 当前输入的密钥字符串
  String? _currentKey;

  /// 是否勾选"保存此暗号到保险库"
  bool _savePassphrase = false;

  bool _usingVaultPassphrase = false;

  /// 是否为协商密钥模式
  bool get _isNegotiatedMode => widget.strawFile.content.kdfAlgorithm != null;

  @override
  void dispose() {
    _cancellationToken?.cancel();
    super.dispose();
  }

  void _handleCancel() {
    if (!_isLoading) {
      Navigator.pop(context);
      return;
    }
    if (_isCancelling) return;
    _isCancelling = true;
    _cancellationToken?.cancel();
    Navigator.pop(context);
  }

  /// 处理密钥变化回调（来自 KeyInput 组件）
  void _onKeyChanged(String? key) {
    setState(() {
      _currentKey = key;
    });
  }

  /// 处理密钥文件加载回调（来自 KeyFileUpload 组件）
  ///
  /// 从 .key 文件解析到密钥后，自动填充到 KeyInput 文本框中。
  void _onKeyFileLoaded(String keyBase64) {
    setState(() {
      _currentKey = keyBase64;
      _errorMessage = null;
    });
    // 将解析到的密钥自动填充到 KeyInput 组件
    _keyInputKey.currentState?.setKey(keyBase64);
  }

  Future<void> _handleDecrypt() async {
    if (_isLoading) return;
    final l10n = AppLocalizations.of(context)!;
    final passphrase = _passphraseInputKey.currentState?.passphrase;
    final entry = _passphraseInputKey.currentState?.selectedEntryId;
    final negotiated = _isNegotiatedMode;
    if (negotiated
        ? (passphrase?.isEmpty ?? true)
        : (_currentKey?.isEmpty ?? true)) {
      setState(
        () => _errorMessage =
            negotiated ? l10n.decryptPassphraseRequired : l10n.errKeyRequired,
      );
      return;
    }

    final token = CancellationToken();
    _cancellationToken = token;
    final crypto = ref.read(cryptoServiceProvider);
    final integrity = ref.read(integrityServiceProvider);
    setState(() {
      _isLoading = true;
      _isCancelling = false;
      _errorMessage = null;
      _lastProgressUpdateTime = null;
      _decryptProgress = 0;
    });
    Uint8List? key;
    try {
      if (negotiated) {
        final content = widget.strawFile.content;
        if (content.saltBase64 == null || content.kdfIterations == null) {
          _errorMessage = l10n.errInvalidFileFormat;
          return;
        }
        final salt = base64Decode(content.saltBase64!);
        key = await crypto.deriveKeyFromPassphrase(
          passphrase: passphrase!,
          salt: salt,
          iterations: content.kdfIterations!,
          cancellationToken: token,
        );
      } else {
        key = base64Decode(_currentKey!);
        if (key.length != KEY_LENGTH_BYTES) {
          _errorMessage = l10n.errInvalidKeyLength;
          return;
        }
      }
      final result = await decryptCard(
        crypto: crypto,
        integrity: integrity,
        parsed: widget.parsedFile,
        path: widget.strawFilePath,
        key: key,
        token: token,
        progress: _throttledSetProgress,
      );
      MemoryUtils.wipeBytes(key);
      key = null;
      if (result == null) {
        _errorMessage = l10n.integrityError;
        return;
      }
      if (!mounted ||
          token.isCancelled ||
          !(ModalRoute.of(context)?.isCurrent ?? false)) {
        if (result.decryptedFilePath != null) {
          await TempFileManager.deleteTempFile(result.decryptedFilePath!);
        }
        return;
      }
      final savePassphrase = negotiated && _savePassphrase;
      final vault =
          entry == null ? null : ref.read(passphraseVaultServiceProvider);
      final root = Navigator.of(context, rootNavigator: true);
      final callback = widget.onDecryptSuccess;
      _keyInputKey.currentState?.clear();
      _passphraseInputKey.currentState?.clear();
      Navigator.pop(context);
      WidgetsBinding.instance.addPostFrameCallback((_) => callback(result));
      if (vault != null && entry != null) {
        try {
          await vault.markUsed(entry);
        } on Exception {
          // 暗号使用记录失败不影响已验证的内容。
        }
      }
      if (savePassphrase && root.mounted) {
        await AddPassphraseDialog.show(
          root.context,
          initialPassphrase: passphrase,
        );
      }
    } on OperationCancelledException {
      if (mounted && !_isCancelling) Navigator.pop(context);
    } on FormatException {
      _errorMessage =
          negotiated ? l10n.errInvalidSaltLength : l10n.errInvalidKeyFormat;
    } on CryptoException catch (e) {
      _errorMessage =
          _mapCryptoExceptionToMessage(e, l10n, isPassphraseMode: negotiated);
    } on Exception {
      _errorMessage = l10n.errDecryptGeneric;
    } finally {
      if (key != null) MemoryUtils.wipeBytes(key);
      crypto.clearSensitiveData();
      _cancellationToken = null;
      if (mounted) {
        setState(() {
          _isLoading = false;
          _decryptProgress = 0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.scrollController != null) return _buildMobile(context);
    final l10n = AppLocalizations.of(context)!;
    final tokens = NeumorphicTokens.ofContext(context);
    final meta = widget.strawFile.meta;

    return PopScope(
      canPop: !_isLoading,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _isLoading) _handleCancel();
      },
      child: Dialog(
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
                      StrawIcons.unlock,
                      size: 22,
                      color: tokens.inkPrimary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        l10n.decrypt,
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
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // ========== 卡片元数据预览 ==========
                        _buildMetaPreview(meta),
                        Divider(
                          height: tokens.spaceLg,
                          color: tokens.divider,
                        ),

                        // ========== 根据加密模式显示不同输入区域 ==========
                        if (_isNegotiatedMode) ...[
                          // 协商密钥模式：显示暗号输入
                          PassphraseDecryptInput(
                            key: _passphraseInputKey,
                            enabled: !_isLoading,
                            onVaultSelectionChanged: (selected) {
                              setState(() {
                                _usingVaultPassphrase = selected;
                                if (selected) _savePassphrase = false;
                              });
                            },
                          ),
                          if (!_usingVaultPassphrase) ...[
                            SizedBox(height: tokens.spaceSm),
                            // 保存暗号到保险库复选框
                            CheckboxListTile(
                              value: _savePassphrase,
                              onChanged: _isLoading
                                  ? null
                                  : (value) {
                                      setState(() {
                                        _savePassphrase = value ?? false;
                                      });
                                    },
                              title: Text(
                                l10n.saveAfterDecrypt,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: tokens.textSecondary,
                                ),
                              ),
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              dense: true,
                              activeColor: tokens.inkPrimary,
                              checkColor: tokens.surface,
                            ),
                          ],
                        ] else ...[
                          // 随机密钥模式：显示密钥输入和文件上传
                          // ========== 方式 A：手动输入密钥 ==========
                          KeyInput(
                            key: _keyInputKey,
                            onKeyChanged: _onKeyChanged,
                          ),
                          SizedBox(height: tokens.spaceMd),

                          // ========== 方式 B：上传 .key 文件 ==========
                          KeyFileUpload(onKeyFileLoaded: _onKeyFileLoaded),
                        ],

                        // ========== 错误提示 ==========
                        if (_errorMessage != null) ...[
                          SizedBox(height: tokens.spaceSm + tokens.spaceXs),
                          NeumorphicContainer(
                            shape: NeumorphicShape.flat,
                            borderRadius: tokens.radiusSmall,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                NeumorphicIcon(
                                  StrawIcons.error,
                                  size: 18,
                                  color: tokens.error,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: TextStyle(
                                      color: tokens.error,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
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
                      key: const ValueKey('decrypt_cancel_button'),
                      label: l10n.cancel,
                      onPressed: _isCancelling ? null : _handleCancel,
                    ),
                    const SizedBox(width: 12),
                    NeumorphicButton(
                      label: _isLoading
                          ? (_isCancelling
                              ? '${l10n.cancel}...'
                              : _decryptProgress > 0
                                  ? '${(_decryptProgress * 100).toInt()}%'
                                  : '解密中...')
                          : l10n.decrypt,
                      style: NeumorphicButtonStyle.primary,
                      icon: _isLoading ? null : StrawIcons.unlock,
                      onPressed: _isLoading ? null : _handleDecrypt,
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

  /// 构建元数据预览区域
  ///
  /// 展示 .straw 文件的公开元数据，帮助用户确认要解密的文件是否正确。
  /// 展示内容包括：标题、发布者、发布日期、描述、标签、匿名标识。
  Widget _buildMetaPreview(CardMeta meta) {
    final tokens = NeumorphicTokens.ofContext(context);
    return NeumorphicContainer(
      shape: NeumorphicShape.flat,
      borderRadius: tokens.radiusSmall,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题
          Text(
            meta.title,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: tokens.textPrimary,
            ),
          ),
          SizedBox(height: tokens.spaceSm),

          // 发布者信息行
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // 匿名标识
              if (meta.isAnonymous)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.warning.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '匿名',
                    style: TextStyle(
                      color: tokens.warning,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              // 发布者代号
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NeumorphicIcon(
                    StrawIcons.globe,
                    size: 16,
                    color: tokens.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      meta.publisherAlias,
                      style: TextStyle(
                        fontSize: 13,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              // 发布日期
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NeumorphicIcon(
                    StrawIcons.document,
                    size: 14,
                    color: tokens.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _formatDate(meta.publishDate),
                    style: TextStyle(
                      fontSize: 12,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),

          // 描述（如果有）
          if (meta.description != null && meta.description!.isNotEmpty) ...[
            SizedBox(height: tokens.spaceSm),
            Text(
              meta.description!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: tokens.textSecondary,
              ),
            ),
          ],

          // 标签列表
          if (meta.tags.isNotEmpty) ...[
            SizedBox(height: tokens.spaceSm),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: meta.tags.map((tag) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.inkWash.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    tag,
                    style: TextStyle(
                      fontSize: 11,
                      color: tokens.inkSecondary,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  /// 格式化 ISO 8601 日期字符串为可读格式
  ///
  /// 将 "2026-05-01T12:00:00Z" 格式化为 "2026-05-01"。
  String _formatDate(String isoDate) {
    try {
      final dateTime = DateTime.parse(isoDate).toLocal();
      return '${dateTime.year}-'
          '${dateTime.month.toString().padLeft(2, '0')}-'
          '${dateTime.day.toString().padLeft(2, '0')}';
    } on Exception {
      return isoDate;
    }
  }

  Widget _buildMobile(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = NeumorphicTokens.ofContext(context);
    final meta = widget.strawFile.meta;

    return PopScope(
      canPop: !_isLoading,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _isLoading) _handleCancel();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle indicator
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: tokens.surfaceAlt,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // 标题
            Row(
              children: [
                NeumorphicIcon(
                  StrawIcons.unlock,
                  size: 22,
                  color: tokens.inkPrimary,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    l10n.decrypt,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: tokens.spaceSm + tokens.spaceXs),
            // Scrollable content
            Flexible(
              child: SingleChildScrollView(
                controller: widget.scrollController,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Meta preview
                    _buildMobileMetaPreview(meta),
                    Divider(
                      height: tokens.spaceLg,
                      color: tokens.divider,
                    ),

                    // Input area based on encryption mode
                    if (_isNegotiatedMode) ...[
                      PassphraseDecryptInput(
                        key: _passphraseInputKey,
                        enabled: !_isLoading,
                        onVaultSelectionChanged: (selected) {
                          setState(() {
                            _usingVaultPassphrase = selected;
                            if (selected) _savePassphrase = false;
                          });
                        },
                      ),
                      if (!_usingVaultPassphrase) ...[
                        SizedBox(height: tokens.spaceSm),
                        // 保存暗号到保险库复选框
                        CheckboxListTile(
                          value: _savePassphrase,
                          onChanged: _isLoading
                              ? null
                              : (value) {
                                  setState(() {
                                    _savePassphrase = value ?? false;
                                  });
                                },
                          title: Text(
                            l10n.saveAfterDecrypt,
                            style: TextStyle(
                              fontSize: 13,
                              color: tokens.textSecondary,
                            ),
                          ),
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          dense: true,
                          activeColor: tokens.inkPrimary,
                          checkColor: tokens.surface,
                        ),
                      ],
                    ] else ...[
                      KeyInput(key: _keyInputKey, onKeyChanged: _onKeyChanged),
                      SizedBox(height: tokens.spaceMd),
                      KeyFileUpload(onKeyFileLoaded: _onKeyFileLoaded),
                    ],

                    // Error message
                    if (_errorMessage != null) ...[
                      SizedBox(height: tokens.spaceSm + tokens.spaceXs),
                      NeumorphicContainer(
                        shape: NeumorphicShape.flat,
                        borderRadius: tokens.radiusSmall,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            NeumorphicIcon(
                              StrawIcons.error,
                              size: 18,
                              color: tokens.error,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(
                                  color: tokens.error,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    SizedBox(height: tokens.spaceMd),
                  ],
                ),
              ),
            ),
            // Fixed bottom action bar
            Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  NeumorphicButton(
                    key: const ValueKey('decrypt_cancel_button'),
                    label: l10n.cancel,
                    onPressed: _isCancelling ? null : _handleCancel,
                  ),
                  const SizedBox(width: 12),
                  NeumorphicButton(
                    label: _isLoading
                        ? (_isCancelling
                            ? '${l10n.cancel}...'
                            : _decryptProgress >= 1.0
                                ? l10n.verifying
                                : _decryptProgress > 0
                                    ? '${(_decryptProgress * 100).toInt()}%'
                                    : '解密中...')
                        : l10n.decrypt,
                    style: NeumorphicButtonStyle.primary,
                    icon: _isLoading ? null : StrawIcons.unlock,
                    onPressed: _isLoading ? null : _handleDecrypt,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileMetaPreview(CardMeta meta) {
    final tokens = NeumorphicTokens.ofContext(context);
    return NeumorphicContainer(
      shape: NeumorphicShape.flat,
      borderRadius: tokens.radiusSmall,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            meta.title,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: tokens.textPrimary,
            ),
          ),
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (meta.isAnonymous)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.warning.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '匿名',
                    style: TextStyle(
                      color: tokens.warning,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NeumorphicIcon(
                    StrawIcons.globe,
                    size: 16,
                    color: tokens.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      meta.publisherAlias,
                      style: TextStyle(
                        fontSize: 13,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NeumorphicIcon(
                    StrawIcons.document,
                    size: 14,
                    color: tokens.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _formatDate(meta.publishDate),
                    style: TextStyle(
                      fontSize: 12,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (meta.description != null && meta.description!.isNotEmpty) ...[
            SizedBox(height: tokens.spaceSm),
            Text(
              meta.description!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: tokens.textSecondary,
              ),
            ),
          ],
          if (meta.tags.isNotEmpty) ...[
            SizedBox(height: tokens.spaceSm),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: meta.tags.map((tag) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.inkWash.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    tag,
                    style: TextStyle(
                      fontSize: 11,
                      color: tokens.inkSecondary,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}
