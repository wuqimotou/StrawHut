// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'card_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$currentCardHash() => r'e6996eeabd82568ab67671d7b2292c3e7a54f1c3';

/// 当前加载的知识卡片 Provider
///
/// 使用 Riverpod 的 @Riverpod 注解定义，用于管理 ReaderScreen 中
/// 当前正在查看的知识卡片文件状态。
///
/// 架构位置：应用层 - Riverpod Provider
/// 状态类型：`AsyncValue<ParsedStrawFile?>`（异步数据流，支持 loading/success/error 状态）
/// keepAlive: false（没有监听者时可自动释放）
///
/// 使用场景：
/// - ReaderScreen 优先加载待处理字节，否则根据扩展名读取文件头或 PNG。
/// - 页面拿到解析结果后展示公开元数据，再请求解密。
///
/// 使用示例：
/// ```dart
/// // 加载文件
/// await ref.read(currentCardProvider.notifier).loadFile(filePath);
/// // 读取状态
/// final cardAsync = ref.watch(currentCardProvider);
/// cardAsync.when(
///   data: (parsed) => showMeta(parsed?.strawFile),
///   loading: () => showLoading(),
///   error: (e, st) => showError(e),
/// );
/// ```
///
/// Copied from [CurrentCard].
@ProviderFor(CurrentCard)
final currentCardProvider = AutoDisposeNotifierProvider<CurrentCard,
    AsyncValue<ParsedStrawFile?>>.internal(
  CurrentCard.new,
  name: r'currentCardProvider',
  debugGetCreateSourceHash:
      const bool.fromEnvironment('dart.vm.product') ? null : _$currentCardHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef _$CurrentCard = AutoDisposeNotifier<AsyncValue<ParsedStrawFile?>>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member, deprecated_member_use_from_same_package
