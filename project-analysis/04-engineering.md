# 04　平台、构建与测试

[返回索引](README.md) · [下一篇　实验与改进顺序](05-findings.md)

## 开发环境

[pubspec.yaml](../pubspec.yaml) 声明 Dart `>=3.4.0 <4.0.0`。[pubspec.lock](../pubspec.lock) 当前解析结果要求 Dart `>=3.11.0 <4.0.0`、Flutter `>=3.38.4`。复现本报告优先使用 **Flutter 3.41.9 stable / Dart 3.11.5**。只满足清单中的 Dart 下限可能无法复用当前锁文件。

| 功能 | 主要依赖 | 本项目中的作用 |
| --- | --- | --- |
| 状态与导航 | flutter_riverpod、riverpod_annotation、go_router | 服务装配、异步状态、页面导航 |
| 文档 | flutter_quill、flutter_quill_extensions、flutter_markdown、image | 编辑与展示、图片嵌入和处理 |
| 加密与摘要 | encrypt、pointycastle、crypto、ffi | 新旧格式算法、分块计算、系统调用 |
| 文件与平台 | file_picker、desktop_drop、path_provider、image_picker、receive_sharing_intent | 选择、拖放、临时目录、相册、外部分享 |
| 设备与本地化 | flutter_secure_storage、package_info_plus、flutter_localizations、intl | 暗号库、运行时版本、语言资源 |
| 开发与测试 | build_runner、riverpod_generator、very_good_analysis、flutter_test、mocktail | 代码生成、规则、单元与组件测试 |

离线解析时 Pub 报告 `flutter_markdown 0.7.7+1` 已停止维护。升级前应固定表格、代码块、链接、中文换行和暗色显示样例。依赖清单含音视频和 PDF 组件，是否保留应结合阅读页实际接入与产品计划决定。

## 平台执行路径

### 计算调度

[FallbackCryptoService](../lib/core/crypto/native/fallback_crypto_service.dart) 在可支持的平台上创建通道并尝试生成随机字节。探测成功时使用 [NativeCryptoService](../lib/core/crypto/native/native_crypto_service.dart)，否则使用 [CryptoService](../lib/core/crypto/crypto_service.dart)。判断具体操作的执行位置时应继续下钻。

| 操作 | 源码路径 |
| --- | --- |
| 随机密钥 | 原生服务调用通道生成随机数据。Windows 进入 BCrypt，Android 进入 Kotlin `SecureRandom` |
| 暗号派生 | 包装器收到取消令牌时直接走 Dart，其他情况可用通道，遇到不支持的派生实现有回退逻辑。当前发布和解密均传取消令牌 |
| v2.1 分块 | 即使选择了原生服务，`nativeEncryptChunkInIsolate` 和对应解密函数仍在 Dart 隔离区中使用 PointyCastle 的 GCM 实现 |
| 并发 | 原生服务先处理首块，再由 [ParallelChunkProcessor](../lib/core/crypto/native/parallel_chunk_processor.dart) 调度后续块，按原索引收集。默认并发在 2 核及以下为 2，3–8 核为核数减 1，更多核心为 8 |

原生分块服务按批并行。路径发布等待每批输出按序写完才继续读取。内存模式及未提供 `onChunk` 的调用仍返回完整密文列表。

### Android

- [Gradle 应用配置](../android/app/build.gradle.kts) 使用 Java/Kotlin 17。对分架构 Release APK 执行 `aapt dump badging`，确认包名 `com.strawhut.strawhut`、版本 `1.4.0+8`、minSdk 24、targetSdk 34、compileSdk 36。打包清单含 `VIEW`、`SEND`、`SEND_MULTIPLE` 及 `application/octet-stream` 声明。
- [插件配置](../android/settings.gradle.kts) 包含 AGP 8.11.1、Kotlin 2.2.20 与 Maven 镜像，[Gradle Wrapper](../android/gradle/wrapper/gradle-wrapper.properties) 使用 8.14 镜像地址。Flutter 依赖离线可用不代表 Android 构建依赖已缓存。
- [MainActivity](../android/app/src/main/kotlin/com/strawhut/strawhut/MainActivity.kt) 注册 [CryptoPlugin](../android/app/src/main/kotlin/com/strawhut/strawhut/CryptoPlugin.kt) 和文件保存通道。前者与 [MethodChannelCryptoChannel](../lib/core/crypto/native/method_channel_crypto_channel.dart) 通过 `com.strawhut.crypto` 通信。后者与 [AndroidFileSaver](../lib/core/platform/android_file_saver.dart) 使用 `com.strawhut.strawhut/file_saver`。 后者还通过 `readSharedContent` 在后台线程读取 `content://`。 `copyToStorage` 在原生线程从路径分段复制。
- [FileSelectionService](../lib/core/file_io/file_selection_service.dart) 按 MIME 类型分派媒体文件，普通文档和卡片优先走 Downloads，并保留平台目录回退。界面返回的目录提示可能只是逻辑位置，验收时应从系统文件管理器确认结果。
- [主清单](../android/app/src/main/AndroidManifest.xml) 声明 VIEW、SEND 和部分 SEND_MULTIPLE 过滤器。需独立检验系统是否显示入口、插件是否给出本地路径、阅读器能否消费。
- release 开启代码和资源压缩，签名配置引用 `debug`。对外分发前应确认预期发布身份、版本号和旧包升级结果。v1.4.0 延续 v1.3.1 的 Android Debug 签名。

### Windows

[Windows CMake](../windows/CMakeLists.txt) 将可执行文件命名为 `strawhut`。宿主与 Flutter 插件位于 [windows](../windows/)，加密系统调用在 Dart 的 [FfiCryptoChannel](../lib/core/crypto/native/ffi_crypto_channel.dart) 和 [WindowsCryptoFfi](../lib/core/crypto/native/windows_crypto_ffi.dart) 内，后者按需加载 `bcrypt.dll` 等库。普通桌面保存调用系统选择器后写入选定路径。发布时需携带 Release 目录中的依赖库和资源。

## 本次复核

在独立临时目录复制 `lib`、`android`、`windows`、`assets`、`test`、`tool` 与项目配置和锁文件。以下命令用于复核工作区。

```powershell
flutter --no-version-check pub get --offline --enforce-lockfile
flutter --no-version-check analyze --no-pub
flutter --no-version-check test --no-pub -r expanded
flutter --no-version-check build apk --release --split-per-abi --no-pub
flutter --no-version-check build windows --release --no-pub
```

- 静态分析输出 `No issues found!`。规则继承 `very_good_analysis` 并排除 `lib/l10n/generated/**`。
- 共 1,298 项测试通过，覆盖教程、旧卡兼容、分享导航、分块写入和双端发布。未采集行覆盖率。
- 首次安装若没有依赖缓存，可去掉 `--offline` 并保留 `--enforce-lockfile`。后续诊断先确认依赖与 SDK，再比较业务结果。
- [中文 ARB](../lib/l10n/arb/app_zh.arb) 与 [英文 ARB](../lib/l10n/arb/app_en.arb) 排除 `@` 元数据后各 185 项，键集合一致。首页、移动端选项和部分错误仍含直接书写的中文文本。

### 测试分布

| 目录 | 测试文件 | 覆盖重点与代表样例 |
| --- | ---: | --- |
| [app](../test/app/) | 3 | 路由、主题、Android 分享导航 |
| [core](../test/core/) | 30 | [加解密矩阵](../test/core/crypto/crypto_scenario_matrix_test.dart)、[流式取消](../test/core/crypto/decrypt_stream_cancellation_test.dart)、[增量校验](../test/core/integrity/incremental_integrity_test.dart)、[文件分块读写](../test/core/file_io/streamed_card_test.dart)、旧卡迁移、暗号库和工具 |
| [data](../test/data/) | 6 | 模型序列化、版本、仓库转发 |
| [presentation](../test/presentation/) | 30 | [双端发布](../test/presentation/dialogs/publish_dialog/shared_publish_test.dart)、[发布保存](../test/presentation/dialogs/publish_dialog/publish_dialog_save_test.dart)、[解密交互](../test/presentation/dialogs/decrypt_dialog/decrypt_dialog_test.dart)、[阅读状态](../test/presentation/screens/reader/reader_screen_test.dart)、首页、编辑与提供器 |
| [入口测试](../test/widget_test.dart) | 1 | 应用 Widget 行为 |

只计算 `test/` 下的 `*_test.dart`，不含 `tool/` 下按需运行的内存测量，另有 `test/presentation/providers/mocks.dart`。部分阅读页测试覆写了旧格式探测函数。原生测试包含平台可用性判断。仓库已移除未使用的 `integration_test` 依赖，当前未见独立的 `integration_test/` 套件或受 Git 跟踪的 GitHub Actions 工作流。

## 开发和发布命令速查

本次在临时副本中重新生成本地化与提供器文件。生成工具提示当前 SDK 语言版本 3.11.0 高于依赖 analyzer 的 3.9.0，构建生成步骤成功，锁文件保持不变。改动 ARB 后运行第一条，改动 Riverpod 注解后运行第二条。生成后检查 Git 差异再跑测试。

```powershell
flutter gen-l10n
dart run build_runner build
flutter test --no-pub test/core/crypto test/core/integrity
flutter test --no-pub test/presentation
```

平台工具链就绪后，可在项目根目录分别构建。

```powershell
flutter build windows --release
flutter build apk --split-per-abi --release
& 'C:\Program Files (x86)\Inno Setup 6\ISCC.exe' tool\windows_installer.iss
```

[Windows 安装脚本](../tool/windows_installer.iss)读取编译后的 `strawhut.exe` 版本，在 `build/release/1.4.0/` 生成当前用户安装包。安装程序和 ZIP 都需包含整个 Release 目录。Git 标签和文件名用三段版本，构建号由 [pubspec.yaml](../pubspec.yaml) 的加号后缀指定。Android 分架构 APK 的 `versionName` 相同，`versionCode` 按架构加偏移。

[build_package.dart](../tool/build_package.dart) 是额外的 Windows 主机打包工具。`--platform windows` 或 `--platform android` 限制目标，默认处理两端，`--skip-build` 会使用已有产物。正常模式先执行 `flutter clean`。它读取三段版本号，忽略构建号 `+8`，将 Windows Release 目录压缩为 `StrawHut_1.4.0_x64.zip`，将分 ABI 的 APK 移至桌面并改名。**脚本会替换同名桌面产物并清理同名临时目录**，打包前应确认目标目录与旧包留存需求。
