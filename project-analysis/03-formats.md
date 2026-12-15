# 03　文件格式与兼容性

[返回索引](README.md) · [下一篇　平台、构建与测试](04-engineering.md)

阅读器需要先展示卡片信息，再决定使用何种输入方式。为此，文件将**公开卡片头**与**加密载荷**分开。匿名选项替换发布者别名，标题、标签、简介、日期和封面仍可见。发布前应逐项检查这些字段。

## 三种对外文件

| 文件 | 本次分析基线的写入方式 | 使用边界 |
| --- | --- | --- |
| `.straw` | 二进制前缀、UTF-8 JSON 头、分块记录 | 富文本和原始文件共用 |
| `.png` | 完整 `.straw` 二进制经 Base64 放入 PNG 文本块 | 仅富文本发布可选。图片可显示不代表内嵌数据仍在 |
| `.key` | 格式版本 `1.0.0` 的 JSON | 随机模式可单独导出。包含实际密钥的 Base64 表示，按密钥材料管理 |

应用版本、容器版本和密钥文件版本各自独立。以下字段按 [FileIOService](../lib/core/file_io/file_io_service.dart) 的写入逻辑和[格式常量](../lib/core/crypto/crypto_constants.dart)整理。

## 二进制容器

整数采用小端序。设实际头部 UTF-8 长度为 H 字节，单块密文长度为 L 字节。

| 起始偏移 | 长度 | 内容 |
| ---: | ---: | --- |
| 0 | 8 | ASCII `STRAWHUT` |
| 8 | 2 | uint16 主版本，当前为 2 |
| 10 | 2 | uint16 次版本，普通新发布写 1，读取分支接受 0 或 1 |
| 12 | 4 | uint32 头部字节长度 H |
| 16 | H | [StrawFile.assembleHeaderToJson](../lib/data/models/straw_file.dart) 的 UTF-8 结果 |
| 16 + H | 逐块重复 | 16 字节 IV、4 字节 uint32 密文长度 L、L 字节密文含认证标签 |

默认明文块上限为 1 MiB。首块加密前以 2 字节 uint16 记录载荷元数据的字节数 M，随后放置 M 字节 JSON，再放正文开头。因此首块正文容量为 `chunkSize - 2 - M`，后续块全部用于正文。原始正文大小不含这段元数据。

**示例。** 若 M 为 64 字节，正文恰好 1 MiB，第一块只能放入 1,048,510 字节正文，剩余 66 字节进入第二块。按原文件大小直接向上取整将少计一块。每块额外包含 16 字节 GCM 标签，记录外另有 20 字节 IV 与长度字段。

### 字段归属

| 位置 | 关键字段 | 作用 |
| --- | --- | --- |
| 公开头顶层 | `format_version` | 三段版本字符串，普通新发布为 `2.1.0` |
| [meta](../lib/data/models/card_meta.dart) | `publisher_alias`、`publish_date`、`title`、`tags`、`description`、`is_anonymous`、可选 `custom_annotations` | 预览与封面。标签最多 10 个，每个最多 20 个字符，简介最多 200 个字符 |
| [content](../lib/data/models/straw_content.dart) | `encryption_algorithm`、`chunk_size`、`total_chunks`、`original_payload_size`、`salt`、`kdf_algorithm`、`kdf_iterations` | 选择解密方式、分块和进度计算。随机模式也可写盐，不能单凭盐判断暗号模式 |
| [integrity](../lib/data/models/integrity_info.dart) | `hash`、`hash_algorithm` | 记录容器级校验值和算法名称 |
| 首个加密块内的 [PayloadMetadata](../lib/core/crypto/crypto_models/payload_metadata.dart) | `source_type`、`original_extension`、可选 `original_file_name` | 解密后决定展示方式和默认保存名 |

读头和全量读取都需要校验格式。`readStrawFileHeader` 只返回头和空分块列表，`readStrawFileFromBytes` 继续解析块。头部长度上限常量为 1 MiB。[FormatValidator](../lib/core/validation/format_validator.dart) 检查 JSON 字段，结构有效与容器校验成功是两步独立判断。

## 版本与校验约定

| 比较项 | 历史二进制 v2.0 | 普通发布 v2.1 |
| --- | --- | --- |
| 次版本 | 0 | 1 |
| 分块算法 | AES-256-GCM | AES-256-GCM |
| 附加认证数据 AAD | 此分支未附加分块上下文 | 固定域标识、从 0 开始的块序号、总块数 |
| 容器校验 | SHA-256，值以 `sha256:` 开头 | HMAC-SHA256，值以 `hmac-sha256:` 开头 |
| 暗号派生 | 历史默认 100,000 次 | 默认 PBKDF2-HMAC-SHA256，600,000 次，16 字节盐 |
| 本次多分块合成样本 | 正文、分块、文件与增量校验均通过 | 正文、分块、文件与增量校验均通过 |

随机密钥为 32 字节。暗号读取使用文件记录的迭代次数。`ICryptoService` 的加密方法默认启用 v2.1，解密方法默认关闭该标志，调用方需要显式传入版本选择。[解密界面](../lib/presentation/dialogs/decrypt_dialog/decrypt_dialog.dart) 根据解析所得 `formatVersion.minor` 选择分支。

[IntegrityService](../lib/core/integrity/integrity_service.dart) 的校验输入包括二进制前缀、**将 `integrity.hash` 置空后重新序列化的头及其新长度**、按原顺序排列的每个块记录。v2.1 先由加密服务派生专用 HMAC 密钥。最终落盘时再把实际校验值写入头。必须保持版本、字段顺序、可选字段和长度计算一致，否则语义相同的 JSON 也可能产生不同的字节序列。

- **发布与迁移**　[封装实现](../lib/core/file_io/card_container.dart) 共用版本和 HMAC 规则。`buildCardContainer` 用于内存输入与迁移。`writeStreamedCard` 在第一块到达时获取实际文件大小和总块数，预留含完整摘要的头部长度。每块按 IV、长度和密文的顺序校验及写入。最后回填正式头，若长度或块数不符则拒绝提交。
- **解密**　内存模式使用 `computeHmacFromChunks` 或 `computeHashFromChunks`，路径流式模式用 `IntegritySink` 随读取更新。两条路径应得到同一值，且应与实际写入值相同。

### PNG 和密钥文件

[CoverImageService](../lib/core/utils/cover_image_service.dart) 在 `IHDR` 之后插入 `tEXt` 块，内容依次为 `strawhut`、零字节以及容器的 Base64 文本。读取时先提取、解码，再复用二进制解析器。容器为 N 字节时，仅 Base64 文本就占 `4 × ceil(N/3)` 字节，另需封面和 PNG 结构。重编码或清理元数据可能移除该块，传输时应保留原文件。

发布界面内的 `_buildKeyFile` 写出 `key_metadata`、`key_data` 与 `integrity`。前者含 ID、生成时间、关联标题、算法和长度，`key_data.key_base64` 保存密钥值。当前构造器把 `integrity.hash` 置为空字符串。导入逻辑可从 [KeyFileUpload](../lib/presentation/dialogs/decrypt_dialog/widgets/key_file_upload.dart) 和 [KeyFile](../lib/data/models/key_file.dart) 追踪。

## 历史 JSON 迁移

[阅读页](../lib/presentation/screens/reader/reader_screen.dart) 支持路径、内存字节和 PNG 内嵌 JSON。路径预检最多读取 1 KiB，允许 UTF-8 BOM 和前导空白。二进制 v2.0 可以直接打开。

[迁移服务](../lib/core/migration/migration_service.dart) 识别 1.x JSON，保留字段顺序并将摘要置空，按旧规则重算 SHA-256。验证通过后，[迁移对话框](../lib/presentation/dialogs/migration_dialog/migration_dialog.dart) 接收原 Base64 密钥或暗号。有盐的旧卡也可能使用随机密钥，模式由 `kdf_algorithm` 决定。暗号派生沿用旧盐和迭代次数。

迁移保留元数据，解密富文本再封装成 v2.1 副本。桌面由用户选择新路径并排他创建，Android 以带时间戳的名称写入下载目录。成功提示要求回读字节一致、头部可解析、HMAC 一致且正文解密后与原文逐字节相同。验证失败时保留原件，桌面还会尝试删除本次创建的副本。详见[实验 A](05-findings.md#实验-a)。
