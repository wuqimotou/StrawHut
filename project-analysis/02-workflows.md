# 02　业务流程与数据生命周期

[返回索引](README.md) · [下一篇　文件格式](03-formats.md)

## 一张卡片如何生成

在[首页操作区](../lib/presentation/screens/home/widgets/action_buttons.dart)选择新建后，富文本先进入编辑器，文件直接进入发布表单。两者都由 [PublishDialog](../lib/presentation/dialogs/publish_dialog/publish_dialog.dart) 处理，入口参数 `initialMode` 固定本次来源。

| 维度 | 富文本模式 | 文件模式 |
| --- | --- | --- |
| 输入 | Quill 文档转为 Delta JSON，再编码成 UTF-8 | 用户所选文件的原始字节或本机路径 |
| 载荷标记 | `rich_text`，扩展名 `delta` | `raw_file`，保留原扩展名和文件名 |
| 容器 | 默认 `.straw`，可选 PNG 封面 | 强制 `.straw` |
| 密钥 | 随机密钥或暗号 | 同左 |
| 成功后 | 清空编辑状态和内存草稿 | 清空已选文件状态 |

**编辑。** [Quill 编辑组件](../lib/presentation/screens/editor/widgets/quill_editor.dart) 在变更后等待 300 毫秒再更新提供器。[编辑页](../lib/presentation/screens/editor/editor_screen.dart) 打开发布窗口前调用 `flushDraft()`，避免最后一段输入还在等待计时器。发布窗口关闭后若共享内容已清空，才清空编辑器控制器。

[工具栏](../lib/presentation/screens/editor/widgets/quill_toolbar.dart) 支持本地图片和 URL。前者经 [ImageService](../lib/core/utils/image_service.dart) 处理成数据 URL，后者把地址写入图片嵌入项。地址随卡片保存并不代表图片内容也随卡片携带。图片处理上限参数为 1920 × 1080，单图大小判断使用估算，全文提示按 Delta 字符串长度判断。这些提示无法精确预测最终容器字节数。

**发布。** 两端都从 `_handlePublish` 进入 [publishCard](../lib/core/file_io/card_publisher.dart)，使用相同的校验、取消和结果处理。弱暗号有二次确认，PNG 有原图传输提醒。文件模式按文件名预填标题，标题会公开。

1. 准备载荷及 `PayloadMetadata`。桌面拖放和两端的文件选择都优先保留路径。仅当输入没有路径且已经提供字节时才走内存分支。
2. 随机模式生成密钥并保留可展示的 Base64 值。暗号模式创建盐并派生密钥，将派生参数写入公开头。
3. 表单生成 `CardMeta`，匿名时别名为 `Anonymous`，时间写为 UTC。路径输入调用 `encryptStream`，写入器在每块完成后更新校验并写入磁盘。富文本等内存输入调用 `encrypt`。
4. 路径输出写入临时文件，成功后才提交。桌面在选定目录内重命名，Android 在后台线程复制到目标存储。PNG 使用完整内存容器生成封面。详见[封装流程](03-formats.md)。
5. 主文件取消保留输入。随机模式可单独导出 `.key`，界面区分已保存、取消和失败，后两种情况仍展示可复制的密钥。暗号模式可选择存入暗号库。

## 同一个文件如何进入阅读器

[ReaderScreen._loadFile](../lib/presentation/screens/reader/reader_screen.dart) 优先检查 `pendingFileBytesProvider`。只有没有待处理字节时，才读取 `path` 查询参数。**路由中有文件名并不意味着阅读器拿到了可随机访问的路径。**

| 入口 | 传递方式 | 对读取方式的影响 |
| --- | --- | --- |
| Windows 首页选择文件 | `pickStrawOrPngFilePath` 请求路径 | `.straw` 先读取头，PNG 全量解析 |
| Windows [拖放](../lib/presentation/screens/home/widgets/drop_zone.dart) | 选取符合扩展名的路径，编码进路由 | `.straw` 走读头路径，PNG 全量读取 |
| Android 文件系统 | `pickStrawOrPngFilePath` 返回插件提供的路径 | 路径可用时同上，路径为空时调用方直接返回 |
| Android 相册 | `image_picker` 读取字节，按 PNG 名称传入 | 从 PNG 文本块中提取内层容器 |
| Android 外部分享 | [应用根节点](../lib/app/app.dart) 读取第一项，使用 `appRouter` 导航 | [IntentHandler](../lib/core/platform/intent_handler.dart) 优先使用本地 `.straw` 路径。原始内容 URI 的二进制卡片由 Kotlin 复制到缓存，PNG 和旧 JSON 使用字节 |

先订阅前台分享，再处理冷启动数据。新事件使之前未完成的读取失效。每次分享使用独立的阅读页键，替换旧页面及其弹窗。阅读页取走待处理字节后立即清空共享状态，失败重试使用页面自己的数据。多文件只打开第一项，无法读取时给出提示。[组件测试](06-reproduction.md#c-分享导航上下文)模拟插件和系统通道，真机行为仍待确认。

### 阅读状态和结果

```mermaid
stateDiagram-v2
    [*] --> loading
    loading --> metaOnly: 解析成功
    loading --> error: 路径或格式错误
    loading --> migrating: 旧 JSON 卡片
    migrating --> Home: 取消或完成后关闭
    error --> loading: 重试
    metaOnly --> metaOnly: 取消或校验未通过
    metaOnly --> decrypted: 解密与完整性校验通过
    decrypted --> decrypted: 重新解密成功
    decrypted --> Home: 退出并清理
```

`Home` 表示导航目的地，其余五个名称对应阅读页的 `ReaderStatus`。旧卡进入[迁移弹窗](../lib/presentation/dialogs/migration_dialog/migration_dialog.dart)，二进制卡片在 [DecryptDialog](../lib/presentation/dialogs/decrypt_dialog/decrypt_dialog.dart) 中解密。

- **输入方式**　按 `content.kdfAlgorithm` 是否存在选择暗号分支或随机密钥分支。前者读取文件中的盐和迭代次数，后者可输入密钥或导入密钥文件。暗号库可提供已保存条目，成功后更新使用记录。
- **解密分支**　有 `.straw` 路径且分块列表为空或原始载荷超过 10 MiB 时，边读边解密到临时文件，同时更新 `IntegritySink`。只读文件头返回空列表，因此小型路径卡片也能进入此分支。完整字节输入通常在内存中解密，再遍历分块完成校验。
- **交付结果**　只有完整性比较通过后才回调 `_handleDecryptSuccess`。校验不匹配时，有临时结果则尝试删除。解析头部成功与正文可读应作为两个独立检查点。

| 内容分类 | 阅读器实际行为 | 对应代码 |
| --- | --- | --- |
| 富文本 | UTF-8 解码后渲染 Quill Delta | [QuillViewer](../lib/presentation/screens/reader/widgets/quill_viewer.dart) |
| 纯文本、Markdown | 按 UTF-8 解码，按类型切换展示 | [TextViewer](../lib/presentation/screens/reader/widgets/text_viewer.dart) |
| 图片、音频、视频、PDF、其他 | 保留或创建临时文件，统一显示保存提示 | [FileSavePrompt](../lib/presentation/screens/reader/widgets/file_save_prompt.dart) |

文本的流式结果会被重新读入内存并尝试删除临时文件。非文本使用 `saveFileFromPath` 直接另存。桌面端从源路径复制，Android 端通过 `copyToStorage` 传递路径与 MIME 类型。取消另存后仍可重试。

## 生命周期与失败处理

| 数据 | 落点与清理 | 验证重点 |
| --- | --- | --- |
| 草稿、语言和主题选择 | 进程内状态，草稿管理器仅持有字符串 | 退出页面与重启进程要分开测试 |
| 卡片、PNG、可选密钥、主动导出的原文件 | 用户或系统选定的目标目录 | 须分别记录主文件和密钥的保存结果 |
| 已保存暗号 | [PassphraseVaultService](../lib/core/passphrase_vault/passphrase_vault_service.dart) 将版本化条目列表交给 `flutter_secure_storage` | [常量](../lib/core/passphrase_vault/passphrase_vault_constants.dart) 限制 10 条。拒绝极弱暗号、重复项和超限写入。服务用实例内的锁串行读改写 |
| 解密临时文件 | [TempFileManager](../lib/core/utils/temp_file_manager.dart) 创建随机名称。校验失败和取消时由解密流程清理，成功后交给阅读页 | 保存成功、页面销毁、暂停或分离时清理。另存期间的短暂失活会保留文件。首页尝试清理残留 |
| 计算期字节与字符串 | 部分路径显式调用 [MemoryUtils](../lib/core/utils/memory_utils.dart)，加密服务本身的 `clearSensitiveData` 为空实现 | 不能把释放引用或删除临时文件表述为所有内存副本已擦除 |

取消依赖 [CancellationToken](../lib/core/utils/cancellation_token.dart) 的检查点。两端发布和解密均传入令牌。发布取消在提交前生效，提交时禁用取消以免误报。解密取消会关闭弹窗。已经启动的隔离区计算仍可能执行至返回。
