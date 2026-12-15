# 01　架构与模块

[返回索引](README.md) · [下一篇　业务流程](02-workflows.md)

项目采用单个 Flutter 应用包。Riverpod 负责服务装配和部分共享状态，GoRouter 管三条页面路由。桌面和 Android 共用发布、解密流程，各自保留适合屏幕尺寸的界面。

## 运行时依赖

```mermaid
flowchart TD
    Main["main · ProviderScope"] --> App["StrawHutApp · MaterialApp.router"]
    App --> Home["/ 首页"]
    App --> Editor["/editor 编辑"]
    App --> Reader["/reader 阅读"]
    Home --> Publish["PublishDialog"]
    Editor --> Publish
    Reader --> Decrypt["DecryptDialog"]
    App --> Intent["Android IntentHandler"]
    Intent --> Card["路径或待接收字节"]
    Card --> Reader
    Reader --> IO["FileIOService"]
    Reader --> Migration["MigrationDialog"]
    Migration --> Services
    Publish --> Publisher["publishCard"]
    Decrypt --> Verify["decryptCard"]
    Publisher --> Services["Riverpod 服务提供器"]
    Verify --> Services
    Services --> Crypto["FallbackCryptoService"]
    Services --> Integrity["IntegrityService"]
    Services --> IO
    Services --> Select["FileSelectionService"]
    Crypto --> Dart["CryptoService"]
    Crypto --> Native["NativeCryptoService"]
    Native --> Channel["Windows FFI 或 Android MethodChannel"]
    Native --> Workers["Dart 分块计算"]
    IO --> Models["StrawFile · ParsedStrawFile · KeyFile"]
    IO --> Validator["FormatValidator"]
```

图中展示主要调用关系。服务在运行时通过提供器获取，应用启动时无需一次创建所有组件。

### 启动与导航

1. [main.dart](../lib/main.dart) 初始化 Flutter 绑定，设置框架和平台异步错误处理。Release 下将 `debugPrint` 设为空操作。排查发布包问题时要保留界面错误码和复现步骤。
2. [app.dart](../lib/app/app.dart) 监听主题与语言，设置字体回退和本地化委托，接收外部分享。文字缩放限制在 0.85–1.1，布局较稳定，但使用系统大字体的用户需单独做可读性验证。
3. [routes.dart](../lib/app/routes.dart) 注册首页、编辑、阅读。在首页新建富文本进入编辑页，直接加密文件打开发布界面。阅读页支持路径查询参数和待处理字节。暗号库与解密通过弹窗或移动端界面进入。旧 JSON 进入迁移弹窗，外部分享用独立页面键替换旧阅读页。

### 分层与实际边界

| 区域 | 核心职责 | 修改时要一起检查 |
| --- | --- | --- |
| [app](../lib/app/) | 路由、亮暗主题、拟物风格设计参数 | [通用组件](../lib/presentation/widgets/)、移动端布局、文字缩放 |
| [screens](../lib/presentation/screens/) | 首页操作、Quill 编辑、阅读状态及内容分派 | 各页的 widgets、内容来源、路由参数 |
| [dialogs](../lib/presentation/dialogs/) | 输入校验、服务调用顺序、进度与取消、结果处理 | 同一文件中的桌面与移动两套实现 |
| [providers](../lib/presentation/providers/) | 依赖注入、共享状态和测试替身注入点 | 注解源文件、生成文件、生命周期与异步返回 |
| [core](../lib/core/) | 加解密、完整性计算、文件操作、格式校验、迁移、暗号库、临时文件 | 服务接口与具体实现、平台差异、序列化约定 |
| [data](../lib/data/) | 文件头与密钥模型、解析结果、仓库包装 | 文件格式与旧版本兼容、字段顺序、可选值 |
| [l10n](../lib/l10n/) | 中英文 ARB 和生成的本地化类 | 硬编码字符串与 [l10n.yaml](../l10n.yaml) |
| [android](../android/) / [windows](../windows/) | 宿主、插件注册、平台集成及构建 | Flutter 依赖、Kotlin 通道、Dart FFI、发布配置 |

[FileRepository](../lib/data/repositories/file_repository.dart) 封装了 `IFileIOService`。阅读页直接取文件服务。路径发布调用 `saveGeneratedFile`，富文本与无路径输入调用 `saveFileBytes`，非文本另存调用 `saveFileFromPath`。迁移在桌面排他新建，Android 写入下载目录。两端均回读迁移副本。

核心层和数据层之间也有双向引用。文件服务依赖 `StrawFile` 等数据模型，[ParsedStrawFile](../lib/data/models/parsed_straw_file.dart) 又包含核心层的 `ChunkInfo`。如果拆包，优先把文件协议模型及相关类型放在同一基础模块，再决定是否保留仓库包装。

## 状态归属

| 状态或入口 | 初始值与寿命 | 消费者与注意事项 |
| --- | --- | --- |
| [appThemeModeProvider](../lib/presentation/providers/theme_provider.dart) / [appLocaleProvider](../lib/presentation/providers/locale_provider.dart) | 跟随系统主题，语言默认中文 | 应用根节点监听。提供器内未写用户偏好文件 |
| [editorContentProvider](../lib/presentation/providers/editor_provider.dart) | 空字符串，明确设置 `keepAlive: true` | 保存 Delta JSON，并同步给 [DraftManager](../lib/core/draft/draft_manager.dart)。后者只持有内存字符串 |
| [pickedFileProvider](../lib/presentation/providers/picked_file_provider.dart) | 初始为空，可携带路径或字节 | 发布表单优先使用路径，有路径时始终按块读写 |
| [pendingFileBytesProvider / currentCardProvider](../lib/presentation/providers/card_provider.dart) | 前者存放待交接的字节与名称，后者提供独立加载接口 | 阅读页取走字节后清空前者，直接调用文件服务，独立维护解析结果与重试数据 |
| [crypto_provider](../lib/presentation/providers/crypto_provider.dart) | 注入加密、完整性、文件、选择与草稿服务 | 加密服务由回退包装器初始化。其他提供器不自动共享同一实例寿命 |
| [passphrase_vault_provider](../lib/presentation/providers/passphrase_vault_provider.dart) | 服务和异步条目列表 | 实际持久化由安全存储插件承担。页面状态销毁后可重新读取 |
| [migration_provider](../lib/presentation/providers/migration_provider.dart) | 组合加密、完整性和文件服务 | 迁移写出由具体服务控制。阅读页另有可替换的旧格式探测函数 |

阅读页还维护 `ReaderStatus`、当前文件路径、临时文件和解密结果。发布和解密的忙碌状态、进度、取消令牌及输入控制器也由各自 Widget 持有。测试提供器通过只能说明状态单元符合预期，导航销毁、连续点击和弹窗返回需要组件测试。

## 规模与维护重点

统计覆盖本次工作区 `lib`、`test` 和 `tool` 下的 Dart 文件，按物理行计，含注释和空行。生成文件包括 `*.g.dart` 及 `lib/l10n/generated`。不含 Kotlin、C++、资源与构建输出。

| 区域 | 文件数 | 行数 |
| --- | ---: | ---: |
| presentation 手写 | 47 | 15,428 |
| core | 52 | 11,221 |
| data | 8 | 1,026 |
| app、入口与 l10n 手写 | 6 | 1,124 |
| **lib 手写小计** | **113** | **28,799** |
| lib 生成代码 | 11 | 2,953 |
| test 含一个辅助文件 | 71 | 26,030 |
| tool | 2 | 352 |

[发布对话框](../lib/presentation/dialogs/publish_dialog/publish_dialog.dart) 2,383 行，[解密对话框](../lib/presentation/dialogs/decrypt_dialog/decrypt_dialog.dart) 1,058 行。两者合计从 5,935 行降到 3,441 行，约占当前手写表现层的 22%。桌面和移动端各自保留布局，交互状态共用，文件处理分别交给[发布服务](../lib/core/file_io/card_publisher.dart)和[解密服务](../lib/core/file_io/card_decryption.dart)。

## 常见改动从哪里开始

- **增加一个可阅读类型**　先改 [ContentTypeClassifier](../lib/core/crypto/crypto_models/content_type_classifier.dart)，再检查阅读页的临时文件判定、展示分派、另存逻辑与 Android MIME 映射。
- **新增元数据字段**　同步修改表单、[CardMeta](../lib/data/models/card_meta.dart)、格式校验、封面与预览。先用旧样本验证添加字段后空摘要头仍能按原版本重建。
- **修改暗号规则**　同时查看 [强度评估](../lib/core/crypto/passphrase_strength_service.dart)、发布表单和暗号库保存逻辑。区分新建规则与历史文件读取需求。
- **新增错误提示**　沿 [异常类型](../lib/core/errors/) 到界面错误码映射，再补中英 ARB、重新生成和运行对应 Widget 测试。
