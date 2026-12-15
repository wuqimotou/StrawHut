// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'crypto_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$cryptoServiceHash() => r'bae000a7fbf890325539e473be4928ee8e75358a';

/// 加密服务 Provider
///
/// 自动释放的服务提供器，创建时探测原生通道。
/// 使用 [FallbackCryptoService] 实现，原生 API 不可用时自动回退到纯 Dart 实现。
///
/// 使用方式：
/// ```dart
/// final crypto = ref.watch(cryptoServiceProvider);
/// final key = await crypto.generateKey();
/// ```
///
/// Copied from [cryptoService].
@ProviderFor(cryptoService)
final cryptoServiceProvider = AutoDisposeProvider<ICryptoService>.internal(
  cryptoService,
  name: r'cryptoServiceProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$cryptoServiceHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef CryptoServiceRef = AutoDisposeProviderRef<ICryptoService>;
String _$integrityServiceHash() => r'672377d60eb48c2dbe6e4f1cae2914a5b6a0b9a0';

/// 完整性校验服务 Provider
///
/// 由 Riverpod 管理并自动释放的 IntegrityService 实例，用于计算和验证文件哈希。
///
/// 使用方式：
/// ```dart
/// final integrity = ref.watch(integrityServiceProvider);
/// final hash = integrity.computeHash(content);
/// ```
///
/// Copied from [integrityService].
@ProviderFor(integrityService)
final integrityServiceProvider = AutoDisposeProvider<IntegrityService>.internal(
  integrityService,
  name: r'integrityServiceProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$integrityServiceHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef IntegrityServiceRef = AutoDisposeProviderRef<IntegrityService>;
String _$fileIOServiceHash() => r'e42071dad168f29d522e44822b1c06198b0c8d09';

/// 文件 I/O 服务 Provider
///
/// 由 Riverpod 管理并自动释放的 FileIOService 实例，用于文件读取和写入操作。
///
/// 使用方式：
/// ```dart
/// final fileIO = ref.watch(fileIOServiceProvider);
/// final strawFile = await fileIO.readStrawFile(filePath);
/// ```
///
/// Copied from [fileIOService].
@ProviderFor(fileIOService)
final fileIOServiceProvider = AutoDisposeProvider<FileIOService>.internal(
  fileIOService,
  name: r'fileIOServiceProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$fileIOServiceHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef FileIOServiceRef = AutoDisposeProviderRef<FileIOService>;
String _$fileSelectionServiceHash() =>
    r'd86bdd23d2493e0054870f9d0ad49c4852d3d261';

/// 文件选择服务 Provider
///
/// 由 Riverpod 管理并自动释放的 FileSelectionService 实例，用于跨平台文件选择操作。
///
/// 使用方式：
/// ```dart
/// final fileSelection = ref.watch(fileSelectionServiceProvider);
/// final bytes = await fileSelection.pickStrawOrPngFile();
/// ```
///
/// Copied from [fileSelectionService].
@ProviderFor(fileSelectionService)
final fileSelectionServiceProvider =
    AutoDisposeProvider<FileSelectionService>.internal(
  fileSelectionService,
  name: r'fileSelectionServiceProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$fileSelectionServiceHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef FileSelectionServiceRef = AutoDisposeProviderRef<FileSelectionService>;
String _$draftManagerHash() => r'97df6e51ea03664f201a940df82f78dcf57e76f0';

/// 草稿管理器 Provider
///
/// 由 Riverpod 管理并自动释放的 DraftManager 实例，用于内存草稿的保存和加载。
///
/// 使用方式：
/// ```dart
/// final draftManager = ref.watch(draftManagerProvider);
/// draftManager.saveToDraft(deltaJson);
/// ```
///
/// Copied from [draftManager].
@ProviderFor(draftManager)
final draftManagerProvider = AutoDisposeProvider<DraftManager>.internal(
  draftManager,
  name: r'draftManagerProvider',
  debugGetCreateSourceHash:
      const bool.fromEnvironment('dart.vm.product') ? null : _$draftManagerHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef DraftManagerRef = AutoDisposeProviderRef<DraftManager>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member, deprecated_member_use_from_same_package
