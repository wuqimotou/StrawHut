# StrawHut Code Wiki

> 2026-12-14 核对 · 应用 `1.3.0+7` · [用户指南](README.md) · [项目分析与实测记录](project-analysis/README.md)

---

## 目录

1. [项目概述](#1-项目概述)
2. [项目架构](#2-项目架构)
3. [核心模块详解](#3-核心模块详解)
   - [3.1 应用入口层 (app/)](#31-应用入口层-app)
   - [3.2 核心服务层 (core/)](#32-核心服务层-core)
   - [3.3 数据模型层 (data/)](#33-数据模型层-data)
   - [3.4 表现层 (presentation/)](#34-表现层-presentation)
   - [3.5 国际化 (l10n/)](#35-国际化-l10n)

4. [关键数据流](#4-关键数据流)
5. [依赖关系](#5-依赖关系)
6. [项目运行方式](#6-项目运行方式)
7. [文件格式规范](#7-文件格式规范)
8. [加密技术规范](#8-加密技术规范)
9. [测试套件](#9-测试套件)
10. [原生平台代码](#10-原生平台代码)
11. [完整依赖清单](#11-完整依赖清单)

---

## 1. 项目概述

StrawHut 用 Flutter 在 Windows 和 Android 上创建、保存、打开加密卡片。加解密在设备上完成。用户可以保存文件与暗号，解密期间可能会写入临时明文。匿名模式仅替换发布者代号。含外部图片地址的富文本可能依赖网络资源。

### 核心技术栈

| 层级 | 技术选型 |
|------|----------|
| 框架 | Flutter 与 Dart，锁文件要求见[开发环境](project-analysis/04-engineering.md) |
| 状态管理 | Riverpod 2.6+ (代码生成) |
| 路由 | go_router 14.6+ |
| 富文本编辑 | flutter_quill 11.5+ |
| 加密 | encrypt 5.0 + pointycastle 3.9 + crypto 3.0 |
| 文件选择 | file_picker 11.0+ |
| 安全存储 | flutter_secure_storage 9.2+ |
| 国际化 | flutter_localizations |
| 代码分析 | very_good_analysis 7.0+ |

### 版本号

- 当前版本: `1.3.0+7`
- 文件格式版本: `.straw v2.1.0`（二进制容器格式，v2.1 增强容器认证）
- 密钥文件版本 `1.0.0`。二进制 v2.0 按原版本校验，旧 JSON 可另存为 v2.1 副本，详见[回归测试](project-analysis/05-findings.md)。
---

## 2. 项目架构

### 运行时依赖

`main` → `ProviderScope` → `StrawHutApp` → 首页、编辑器、阅读器。页面与对话框通过提供器取得服务。文件服务解析数据模型，模型中的 `ParsedStrawFile` 又持有核心层的分块类型。详见[依赖图与状态归属](project-analysis/01-architecture.md)。

### 目录结构

```
lib/
├── main.dart                        # 应用入口
├── app/
│   ├── app.dart                     # MaterialApp 根组件配置
│   ├── neumorphic_tokens.dart       # 跨组件视觉令牌
│   ├── routes.dart                  # go_router 路由定义
│   └── theme.dart                   # 亮色/暗色主题配置
├── core/
│   ├── crypto/
│   │   ├── crypto_constants.dart    # 加密常量定义
│   │   ├── crypto_models.dart       # 加密模型聚合导出
│   │   ├── crypto_service.dart      # 加密服务接口与实现
│   │   ├── passphrase_strength_service.dart  # 暗号强度评估
│   │   ├── crypto_models/           # 加密相关数据模型
│   │   │   ├── chunk_info.dart
│   │   │   ├── content_type_classifier.dart
│   │   │   ├── decryption_result.dart
│   │   │   ├── encrypt_result.dart
│   │   │   ├── encrypted_content.dart
│   │   │   ├── generated_key.dart
│   │   │   ├── passphrase_strength.dart
│   │   │   ├── payload_metadata.dart
│   │   │   └── source_type.dart
│   │   └── native/                  # 原生加密实现
│   │       ├── fallback_crypto_service.dart
│   │       ├── ffi_crypto_channel.dart
│   │       ├── method_channel_crypto_channel.dart
│   │       ├── native_crypto_service.dart
│   │       ├── parallel_chunk_processor.dart  # 多核并行分块处理器
│   │       ├── platform_crypto_channel.dart
│   │       └── windows_crypto_ffi.dart
│   ├── draft/
│   │   ├── draft_manager.dart       # 内存草稿管理器
│   │   └── draft_models.dart
│   ├── errors/
│   │   ├── crypto_exception.dart
│   │   ├── file_exception.dart
│   │   ├── format_exception.dart
│   │   └── strawhut_exception.dart
│   ├── file_io/
│   │   ├── binary_header.dart       # 版本前缀与头部
│   │   ├── card_container.dart      # 内存封装与分块写入
│   │   ├── card_decryption.dart     # 解密、校验与失败清理
│   │   ├── card_publisher.dart      # 发布与密钥导出结果
│   │   ├── legacy_card.dart         # 旧 JSON 识别
│   │   ├── file_extensions.dart
│   │   ├── file_io_service.dart     # 文件读写服务
│   │   └── file_selection_service.dart  # 文件选择服务
│   ├── integrity/
│   │   ├── integrity_constants.dart
│   │   └── integrity_service.dart   # SHA-256 / HMAC-SHA256 完整性校验
│   ├── migration/
│   │   └── migration_service.dart   # 旧版格式迁移
│   ├── passphrase_vault/
│   │   ├── passphrase_entry.dart
│   │   ├── passphrase_vault_constants.dart
│   │   ├── passphrase_vault_exception.dart
│   │   └── passphrase_vault_service.dart  # 暗号保险库
│   ├── platform/
│   │   ├── android_file_saver.dart  # Android 文件保存
│   │   └── intent_handler.dart      # Android Intent 处理
│   ├── utils/
│   │   ├── base64_utils.dart
│   │   ├── cancellation_token.dart
│   │   ├── cover_image_service.dart # PNG 封面生成/提取
│   │   ├── date_utils.dart
│   │   ├── image_service.dart
│   │   ├── memory_utils.dart        # 敏感数据内存清理
│   │   └── temp_file_manager.dart   # 临时文件管理
│   └── validation/
│       ├── format_validator.dart    # 文件格式验证器
│       └── validation_result.dart
├── data/
│   ├── models/
│   │   ├── card_meta.dart           # 卡片元数据模型
│   │   ├── format_version.dart      # 格式版本
│   │   ├── integrity_info.dart      # 完整性信息
│   │   ├── key_file.dart            # 密钥文件模型
│   │   ├── parsed_straw_file.dart   # 解析后的.straw文件
│   │   ├── straw_content.dart       # 加密内容描述
│   │   └── straw_file.dart          # .straw文件主模型
│   └── repositories/
│       └── file_repository.dart     # 文件仓库（仓储模式）
├── l10n/                            # 国际化
│   ├── arb/
│   │   ├── app_en.arb
│   │   └── app_zh.arb
│   ├── generated/
│   └── l10n.dart
└── presentation/
    ├── dialogs/
    │   ├── decrypt_dialog/          # 解密对话框
    │   ├── migration_dialog/        # 迁移对话框
    │   ├── passphrase_vault_dialog/ # 暗号保险库对话框
    │   └── publish_dialog/          # 发布对话框
    ├── providers/
    │   ├── card_provider.dart       # 卡片状态管理
    │   ├── crypto_provider.dart     # 加密服务依赖注入
    │   ├── editor_provider.dart     # 编辑器状态管理
    │   ├── locale_provider.dart     # 语言设置
    │   ├── migration_provider.dart  # 迁移状态管理
    │   ├── passphrase_vault_provider.dart
    │   ├── picked_file_provider.dart
    │   └── theme_provider.dart      # 主题设置
    ├── screens/
    │   ├── editor/                  # 编辑器页面
    │   ├── home/                    # 首页
    │   └── reader/                  # 阅读器页面
    └── widgets/                     # 通用组件
        ├── error_banner.dart
        ├── loading_indicator.dart
        ├── neumorphic_button.dart
        ├── neumorphic_container.dart
        ├── neumorphic_icon.dart
        ├── platform_adaptive_button.dart
        ├── quill_content_styles.dart # 编辑/预览/阅读共享富文本样式
        └── responsive_utils.dart
```

---

## 3. 核心模块详解

### 3.1 应用入口层 (app/)

#### main.dart — 应用入口点

[main.dart](lib/main.dart)

应用启动函数，负责：

1. 初始化 Flutter 框架 (`WidgetsFlutterBinding.ensureInitialized()`)
2. 配置全局错误捕获 (`FlutterError.onError` + `PlatformDispatcher.instance.onError`)
3. 使用 `ProviderScope` 包裹应用以启用 Riverpod 状态管理
4. 调用 `runApp` 启动 `StrawHutApp`

#### app.dart — 应用根组件

[app.dart](lib/app/app.dart)

`StrawHutApp` 是 `ConsumerStatefulWidget`，负责：

- 配置 Material 3 亮色/暗色主题
- 集成 go_router 路由系统
- 配置中英文本地化（flutter_localizations + flutter_quill）
- 跨平台中文字体支持（微软雅黑/苹方/思源黑体）
- Android Intent 处理（接收外部应用分享的文件）

#### routes.dart — 路由配置

[routes.dart](lib/app/routes.dart)

| 路径 | 页面 | 说明 |
|------|------|------|
| `/` | HomeScreen | 首页，应用默认路由 |
| `/editor` | EditorScreen | 编辑器页面，新建/编辑知识卡片 |
| `/reader` | ReaderScreen | 阅读器页面，查看解密后的内容 |

#### theme.dart — 主题配置

[theme.dart](lib/app/theme.dart)
- Material 3 配色取自 [NeumorphicTokens](lib/app/neumorphic_tokens.dart)，主题主色使用 `inkPrimary`。
- 同一套视觉参数供亮色和暗色主题使用。
- 亮色/暗色主题各配置完整的 TextTheme + ButtonTheme
- 跨平台中文字体回退链

---

### 3.2 核心服务层 (core/)

#### 3.2.1 加密服务 (crypto/)

##### crypto_service.dart — 加密服务接口与实现

[crypto_service.dart](lib/core/crypto/crypto_service.dart)

**核心接口：`ICryptoService`**

| 方法 | 说明 |
|------|------|
| `generateKey()` | 使用 CSPRNG 生成 32 字节 AES-256 密钥 |
| `deriveKeyFromPassphrase()` | PBKDF2-HMAC-SHA256。Dart 实现使用 `compute`，原生服务经平台通道派生 |
| `encrypt()` | 统一加密接口：分块加密，第一块含 PayloadMetadata 前缀；`useV21Security` 控制是否绑定 AAD；支持 `cancellationToken` 取消 |
| `decrypt()` | 统一解密接口：还原 PayloadMetadata + PayloadBytes；`useV21Security` 控制是否验证 AAD；支持 `cancellationToken` 取消 |
| `encryptStream()` | 逐块读取和加密。有 `onChunk` 时按顺序等待写入，返回的 `chunks` 为空。未提供回调时保留列表 |
| `decryptStream()` | 流式解密（大文件）：从 .straw 文件逐块解密写入目标文件；支持 `useV21Security`；支持 `cancellationToken` 取消 |
| `decryptLegacyContent()` | 解密旧版单块加密内容 |
| `deriveHmacKey()` | v2.1 容器认证：从加密密钥派生 HMAC 密钥（`HMAC-SHA256(encKey, LABEL)`） |
| `clearSensitiveData()` | 内部清理钩子，当前无状态实现为空操作，调用方管理其持有的数据 |

**实现类：`CryptoService`**

- 依赖 `IntegrityService` 注入
- 每个分块通过 `Flutter.compute()` 在独立 Isolate 中加密/解密
- 分块格式：第一块为 `[2B MetadataLength(uint16 LE)] + [MetadataBytes] + [Payload]`，后续块为纯 Payload
- Isolate 顶层函数：`_encryptChunkInIsolate`、`_decryptChunkInIsolate`、`_deriveKeyFromPassphraseIsolate`

##### crypto_constants.dart — 加密常量

[crypto_constants.dart](lib/core/crypto/crypto_constants.dart)

| 常量 | 值 | 说明 |
|------|-----|------|
| `ENCRYPTION_ALGORITHM_AES_256_GCM` | `'AES-256-GCM'` | 加密算法标识 |
| `KEY_LENGTH_BYTES` | 32 | 密钥长度（256位） |
| `NATIVE_IV_LENGTH_BYTES` | 12 | 原生单次加密接口 |
| `CHUNK_IV_LENGTH_BYTES` | 16 | 分块 IV 长度 |
| `GCM_TAG_LENGTH_BYTES` | 16 | GCM 认证标签长度 |
| `SALT_LENGTH_BYTES` | 16 | PBKDF2 盐值长度 |
| `KDF_ITERATIONS` | 600000 | 新暗号卡片默认迭代次数，解密按文件参数 |
| `DEFAULT_CHUNK_SIZE` | 1048576 (1 MiB) | 默认分块大小 |
| `STRAW_MAGIC_BYTES` | `"STRAWHUT"` | 二进制文件 Magic Bytes |
| `BINARY_FORMAT_MAJOR` | 2 | 二进制格式主版本 |
| `BINARY_FORMAT_MINOR` | 1 | 二进制格式次版本（v2.1 增强容器认证） |
| `BINARY_FORMAT_MINOR_V20` | 0 | v2.0 识别分支，见兼容性实验 |
| `BINARY_FORMAT_MINOR_V21` | 1 | v2.1 新版次版本号（AAD + HMAC） |
| `HASH_ALGORITHM_HMAC_SHA256` | `'HMAC-SHA256'` | v2.1 HMAC-SHA256 算法标识 |
| `MAX_HEADER_SIZE_BYTES` | 1048576 (1MiB) | JSON Header 最大字节数（DoS 防护） |
| `MAX_CHUNK_CIPHERTEXT_BYTES` | 2097152 (2MiB) | 单块密文最大字节数（DoS 防护） |
| `MAX_TOTAL_CHUNKS_LIMIT` | 1048576 | 最大分块数上限（DoS 防护） |
| `PASSPHRASE_MIN_LENGTH` | 8 | 口令最小长度 |
| `MAX_TAGS_COUNT` | 10 | 标签最大数量 |
| `MAX_TAG_LENGTH` | 20 | 标签最大长度 |
| `MAX_DESCRIPTION_LENGTH` | 200 | 描述最大长度 |

##### fallback_crypto_service.dart — 带回退的加密服务

[fallback_crypto_service.dart](lib/core/crypto/native/fallback_crypto_service.dart)

- [NativeCryptoService](lib/core/crypto/native/native_crypto_service.dart) 使用 Android MethodChannel 或 Windows FFI 请求随机密钥和 PBKDF2。
- 随机数通道探测失败时选择 Dart 实现。即便选择原生服务，v2.1 容器分块仍在 Dart 隔离区使用 PointyCastle。
- 发布和解密均传入取消令牌，暗号派生走 Dart，计算前后检查取消。

##### 加密数据模型

| 模型 | 文件 | 说明 |
|------|------|------|
| `ChunkInfo` | [chunk_info.dart](lib/core/crypto/crypto_models/chunk_info.dart) | 分块信息：IV + 加密数据 |
| `PayloadMetadata` | [payload_metadata.dart](lib/core/crypto/crypto_models/payload_metadata.dart) | 载荷元数据：sourceType + originalExtension + originalFileName |
| `SourceType` | [source_type.dart](lib/core/crypto/crypto_models/source_type.dart) | 内容来源枚举：richText / rawFile |
| `EncryptResult` | [encrypt_result.dart](lib/core/crypto/crypto_models/encrypt_result.dart) | 加密结果：chunks + chunkSize + totalChunks |
| `DecryptResult` | [encrypt_result.dart](lib/core/crypto/crypto_models/encrypt_result.dart) | 解密结果：payloadMetadata + payloadBytes + decryptedFilePath |
| `DecryptStreamResult` | [encrypt_result.dart](lib/core/crypto/crypto_models/encrypt_result.dart) | 流式解密结果：payloadMetadata + targetPath |
| `GeneratedKey` | [generated_key.dart](lib/core/crypto/crypto_models/generated_key.dart) | 生成的密钥：bytes + base64 |
| `ContentTypeClassifier` | [content_type_classifier.dart](lib/core/crypto/crypto_models/content_type_classifier.dart) | 内容类型分类器 |

#### 3.2.2 文件 I/O 服务 (file_io/)

##### file_io_service.dart — 文件 I/O 服务

[file_io_service.dart](lib/core/file_io/file_io_service.dart)

**核心接口：`IFileIOService`**

| 方法 | 说明 |
|------|------|
| `readStrawFile()` | 读取 .straw 文件（全量加载） |
| `readStrawFileHeader()` | 流式读取 .straw 文件头部（不加载分块数据） |
| `readStrawFileFromBytes()` | 从字节数据读取 .straw 文件 |
| `writeStrawFile()` | 写入 .straw 文件（支持原子写入） |
| `buildBinaryFileBytes()` | 构建二进制文件字节（不写入磁盘） |
| `buildBinaryFileBytesWithIntegrity()` | 富文本、无路径字节输入及旧 JSON 迁移使用，返回内存容器。路径输入用 `writeStreamedCard` |
| `readStrawPng()` | 读取 PNG 中嵌入的 .straw 数据 |
| `readStrawPngFromBytes()` | 从字节数据读取 PNG 中嵌入的 .straw 数据 |
| `readKeyFile()` | 读取 .key 密钥文件 |
| `readKeyFileFromBytes()` | 从字节数据读取 .key 文件 |
| `writeKeyFile()` | 写入 .key 密钥文件 |

**二进制 .straw v2.0/v2.1 解析流程：**

1. 验证 Magic Bytes `"STRAWHUT"`（8字节）
2. 读取版本号：Major(2B uint16 LE) + Minor(2B uint16 LE)
3. 读取 Header Size (4B uint32 LE)，校验 `≤ MAX_HEADER_SIZE_BYTES`（DoS 防护）
4. 读取 JSON Header（UTF-8 编码）
5. 调用 `FormatValidator.validateStrawFormat()` 验证格式
6. 解析分块数据：每个分块 = IV(16B) + DataSize(4B uint32 LE) + EncryptedData
   - 只读头部时返回空分块列表，后续由流式解密读取块记录。

7. 解密界面根据 JSON 头的次版本选择分支。
   - minor=0（v2.0）：GCM 无 AAD，SHA-256 完整性校验
   - minor=1（v2.1）：GCM 绑定 AAD，HMAC-SHA256 完整性校验

##### file_selection_service.dart — 文件选择服务

[文件选择服务](lib/core/file_io/file_selection_service.dart) 封装卡片与密钥文件选择、封面选择和平台保存。
- 选择 .straw / .png 文件
- 选择 .key 密钥文件
- 发布表单直接调用 `FilePicker` 选择原始文件。
- `saveGeneratedFile` 在临时目录写完路径输入的卡片，桌面端再重命名到选定位置，Android 再复制到系统媒体库或下载目录。
- `saveFileFromPath` 直接从已解密的文件另存，避免将整份明文载入 Dart。

#### 3.2.3 完整性校验 (integrity/)

##### integrity_service.dart — 完整性校验服务

[integrity_service.dart](lib/core/integrity/integrity_service.dart)

**核心接口：`IIntegrityService`**

| 方法 | 说明 |
|------|------|
| `computeHash()` | 对 JSON 字符串计算 SHA-256 哈希 |
| `computeHashFromBytes()` | 对字节数据计算 SHA-256 哈希 |
| `computeHashFromStrawFile()` | 从 .straw 文件流式计算 SHA-256（逐块更新哈希，内存友好） |
| `computeHashFromChunks()` | 从内存中的分块数据计算 SHA-256 |
| `computeHmacFromBytes()` | v2.1：对字节数据计算 HMAC-SHA256（需传入 HMAC 密钥） |
| `computeHmacFromStrawFile()` | v2.1：从 .straw 文件流式计算 HMAC-SHA256 |
| `computeHmacFromChunks()` | 对已解析分块计算 v2.1 的容器校验值 |
| `createIntegritySink()` | 在组装或流式解密时逐块更新校验值 |
| `verifyIntegrity()` | 验证完整性：重新计算哈希并比对 |

哈希格式：
- v2.0：`"sha256:{64位十六进制字符}"`（无密钥 SHA-256）
- v2.1：`"hmac-sha256:{64位十六进制字符}"`（HMAC-SHA256，防止攻击者重算哈希绕过校验）

#### 3.2.4 暗号保险库 (passphrase_vault/)

##### passphrase_vault_service.dart — 暗号保险库服务

[passphrase_vault_service.dart](lib/core/passphrase_vault/passphrase_vault_service.dart)

**核心接口：`IPassphraseVaultService`**

| 方法 | 说明 |
|------|------|
| `getAllEntries()` | 获取所有暗号条目（按创建时间降序） |
| `savePassphrase()` | 保存暗号（强度检查 + 去重 + 容量检查） |
| `deletePassphrase()` | 删除指定暗号 |
| `clearAll()` | 清空保险库 |
| `containsPassphrase()` | 检查暗号是否已存在 |
| `getEntryCount()` | 获取条目数量 |
| `markUsed()` | 更新使用次数和最后使用时间 |

使用 `flutter_secure_storage` 保存最多 10 条暗号。每个服务实例通过 `Completer` 串行处理读改写。

#### 3.2.5 迁移服务 (migration/)

##### migration_service.dart — 迁移服务

[migration_service.dart](lib/core/migration/migration_service.dart)

[阅读页](lib/presentation/screens/reader/reader_screen.dart) 将旧 JSON 交给迁移弹窗。原件保留，副本与普通发布共用 v2.1 封装。保存后重新解析、校验 HMAC 并解密对比正文，详见[回读实验](project-analysis/05-findings.md#实验-a)。

| 方法 | 说明 |
|------|------|
| `isOldFormat()` | 检测字节数据是否为旧版 JSON 格式 |
| `isOldFormatFile()` | 最多读取文件前 1 KiB 识别候选 JSON |
| `parseLegacy()` / `migrateLegacy()` | 验证旧 JSON 摘要，按随机密钥或暗号模式解密，生成副本 |
| `migrateFromDecryptedContent()` | 将已解密的旧版内容用新格式重新加密保存 |

#### 3.2.6 草稿管理 (draft/)

##### draft_manager.dart — 内存草稿管理器

[draft_manager.dart](lib/core/draft/draft_manager.dart)

纯内存存储，不写入磁盘。应用关闭后自动清空。

| 方法 | 说明 |
|------|------|
| `saveToDraft()` | 保存 Delta JSON 到内存 |
| `loadFromDraft()` | 读取草稿，无草稿返回 null |
| `clearDraft()` | 清空草稿 |
| `hasDraft()` | 检查是否存在非空草稿 |

#### 3.2.7 格式验证 (validation/)

##### format_validator.dart — 格式验证器

[format_validator.dart](lib/core/validation/format_validator.dart)

验证 .straw 和 .key 文件的 JSON 结构是否符合规范。

**验证项：**
- 顶层必填字段（format_version, meta, content, integrity）
- 版本号主版本兼容性（v2.x）
- 加密算法必须为 `AES-256-GCM`
- 卡片头接受 `SHA-256` 与 `HMAC-SHA256` 两种算法标识
- 格式验证和解密时对容器重新计算校验值是两个步骤
- 密钥长度：256 位
- 标签数量/长度限制
- 描述长度限制
- 二进制 Magic Bytes 校验

#### 3.2.8 平台适配 (platform/)

| 文件 | 说明 |
|------|------|
| [android_file_saver.dart](lib/core/platform/android_file_saver.dart) | Android 文件保存：多媒体存入相册，其他文件存入下载目录 |
| [intent_handler.dart](lib/core/platform/intent_handler.dart) | 接收 Android 初始及前台分享，支持路径、`file://` 与 `content://`。只打开第一项，由阅读页解析一次 |

#### 3.2.9 工具类 (utils/)

| 文件 | 说明 |
|------|------|
| [memory_utils.dart](lib/core/utils/memory_utils.dart) | 敏感数据内存清理：逐字节置零 (`wipeBytes`) |
| [base64_utils.dart](lib/core/utils/base64_utils.dart) | Base64 编解码工具 |
| [cancellation_token.dart](lib/core/utils/cancellation_token.dart) | 可取消操作令牌：支持解密过程的取消 |
| [cover_image_service.dart](lib/core/utils/cover_image_service.dart) | PNG 封面生成与 .straw 数据嵌入/提取 |
| [temp_file_manager.dart](lib/core/utils/temp_file_manager.dart) | 管理临时目录、随机文件名和清理操作 |
| [date_utils.dart](lib/core/utils/date_utils.dart) | 日期格式化工具 |
| [image_service.dart](lib/core/utils/image_service.dart) | 图片处理服务 |

#### 3.2.10 错误处理 (errors/)

| 异常类 | 文件 | 说明 |
|--------|------|------|
| `StrawHutException` | [strawhut_exception.dart](lib/core/errors/strawhut_exception.dart) | 基础异常类，含 code 字段 |
| `CryptoException` | [crypto_exception.dart](lib/core/errors/crypto_exception.dart) | 加密相关异常 |
| `FileException` | [file_exception.dart](lib/core/errors/file_exception.dart) | 文件 I/O 异常 |
| `StrawFormatException` | [format_exception.dart](lib/core/errors/format_exception.dart) | 格式验证异常 |

---

### 3.3 数据模型层 (data/)

#### 3.3.1 数据模型 (models/)

| 模型 | 文件 | 说明 |
|------|------|------|
| `StrawFile` | [straw_file.dart](lib/data/models/straw_file.dart) | .straw 文件主模型：formatVersion + meta + content + integrity |
| `ParsedStrawFile` | [parsed_straw_file.dart](lib/data/models/parsed_straw_file.dart) | 解析后的文件：strawFile + chunks |
| `CardMeta` | [card_meta.dart](lib/data/models/card_meta.dart) | 卡片元数据：publisherAlias, publishDate, title, tags, description, isAnonymous |
| `StrawContent` | [straw_content.dart](lib/data/models/straw_content.dart) | 加密内容描述：encryptionAlgorithm, chunkSize, totalChunks, originalPayloadSize, salt, kdf |
| `KeyFile` | [key_file.dart](lib/data/models/key_file.dart) | 密钥文件模型：formatVersion + keyMetadata + keyData + integrity |
| `KeyMetadata` | [key_file.dart](lib/data/models/key_file.dart) | 密钥元信息：keyId, createdAt, keyAlgorithm, keyLengthBits |
| `KeyData` | [key_file.dart](lib/data/models/key_file.dart) | 密钥数据：keyBase64, encoding |
| `FormatVersion` | [format_version.dart](lib/data/models/format_version.dart) | 语义化版本号 |
| `IntegrityInfo` | [integrity_info.dart](lib/data/models/integrity_info.dart) | 完整性信息：hash + hashAlgorithm |

头部模型通过手写的 `fromJson` / `toJson` 转换。`ParsedStrawFile` 将头部与二进制分块关联。

#### 3.3.2 数据仓库 (repositories/)

##### file_repository.dart — 文件仓库

[file_repository.dart](lib/data/repositories/file_repository.dart)

该类包装 `IFileIOService`。当前页面通过 Riverpod 直接获取服务，普通发布通过 `FileSelectionService` 保存。仓库类提供以下接口。

| 方法 | 说明 |
|------|------|
| `loadStrawFile()` | 加载 .straw 文件 |
| `loadStrawPng()` | 加载 PNG 中嵌入的 .straw 数据 |
| `saveStrawFile()` | 保存 .straw 文件（支持原子写入） |
| `loadKeyFile()` | 加载 .key 密钥文件 |
| `saveKeyFile()` | 保存 .key 密钥文件 |

---

### 3.4 表现层 (presentation/)

#### 3.4.1 页面 (screens/)

##### HomeScreen — 首页

[home_screen.dart](lib/presentation/screens/home/home_screen.dart)

- 应用入口页面，展示 Logo 和欢迎文字
- “发布知识卡片”打开来源选择，富文本进入编辑器，文件进入发布窗口。
- “解密知识卡片”选择 .straw 或 PNG 后导航至阅读器。
- 桌面端拖拽区域（DropZone）
- Android 双击返回键退出
- 暗号保险库入口按钮
- 帮助教程按钮
- 版本号显示

##### EditorScreen — 编辑器

[editor_screen.dart](lib/presentation/screens/editor/editor_screen.dart)

- 基于 flutter_quill 的富文本编辑器
- 编辑/预览模式切换
- 防抖草稿自动保存
- 发布按钮 → 弹出 PublishDialog
- 离开确认对话框（未保存内容提示）
- 应用后台恢复时草稿恢复提示

##### ReaderScreen — 阅读器

[reader_screen.dart](lib/presentation/screens/reader/reader_screen.dart)

正常流程为 `loading` → `metaOnly` → `decrypted`，加载失败进入 `error`，可重试。

解密后根据内容类型选择不同查看器：
- `richText` → QuillViewer（富文本渲染）
- `text` → TextViewer（纯文本）
- `markdown` → TextViewer（Markdown 渲染）
- `image/audio/video/pdf/other` → FileSavePrompt（保存到本地）

#### 3.4.2 对话框 (dialogs/)

| 对话框 | 说明 |
|--------|------|
| PublishDialog | 收集公开元数据、密钥模式、来源和输出格式。仅富文本允许 PNG，随机模式可选导出 .key |
| DecryptDialog | 按文件参数接收密钥或暗号，负责进度、取消和解密后的校验 |
| PassphraseVaultDialog | 暗号保险库管理：添加/删除暗号、查看列表 |
| MigrationDialog | 阅读页检测到旧 JSON 时打开，验证原件、请求凭据、显示副本保存位置或失败提示 |

#### 3.4.3 状态管理 (providers/)

| Provider | 文件 | 类型 | 说明 |
|----------|------|------|------|
| `cryptoServiceProvider` | [crypto_provider.dart](lib/presentation/providers/crypto_provider.dart) | AutoDisposeProvider | 带回退的加密服务 |
| `integrityServiceProvider` | [crypto_provider.dart](lib/presentation/providers/crypto_provider.dart) | Provider | 完整性校验服务 |
| `fileIOServiceProvider` | [crypto_provider.dart](lib/presentation/providers/crypto_provider.dart) | Provider | 文件 I/O 服务 |
| `fileSelectionServiceProvider` | [crypto_provider.dart](lib/presentation/providers/crypto_provider.dart) | Provider | 文件选择服务 |
| `draftManagerProvider` | [crypto_provider.dart](lib/presentation/providers/crypto_provider.dart) | Provider | 草稿管理器 |
| `currentCardProvider` | [card_provider.dart](lib/presentation/providers/card_provider.dart) | Notifier (keepAlive: false) | 独立的卡片加载接口。阅读页直接使用文件服务并持有解析结果 |
| `pendingFileBytesProvider` | [card_provider.dart](lib/presentation/providers/card_provider.dart) | StateProvider | 待处理的文件字节 |
| `editorContentProvider` | [editor_provider.dart](lib/presentation/providers/editor_provider.dart) | Notifier (keepAlive: true) | 编辑器内容 + 草稿同步 |
| `appThemeModeProvider` | [theme_provider.dart](lib/presentation/providers/theme_provider.dart) | Notifier | 主题模式 (system/light/dark) |
| `appLocaleProvider` | [locale_provider.dart](lib/presentation/providers/locale_provider.dart) | Notifier | 语言设置 |
| `passphraseVaultServiceProvider` / `passphraseEntriesProvider` | [passphrase_vault_provider.dart](lib/presentation/providers/passphrase_vault_provider.dart) | Provider / FutureProvider | 暗号库与异步条目列表 |
| `pickedFileProvider` | [picked_file_provider.dart](lib/presentation/providers/picked_file_provider.dart) | Notifier | 已选择的文件 |
| `migrationCheckProvider` | [reader_screen.dart](lib/presentation/screens/reader/reader_screen.dart) | Provider | 旧版格式检测（可注入） |
| `migrationServiceProvider` | [migration_provider.dart](lib/presentation/providers/migration_provider.dart) | Provider | 迁移写出服务 |

---

### 3.5 国际化 (l10n/)

[中文](lib/l10n/arb/app_zh.arb) 和 [英文](lib/l10n/arb/app_en.arb) 资源由 `flutter gen-l10n` 生成。两端教程共用同一套文案。首页操作按钮等仍有硬编码中文。

- `app_en.arb` / `app_zh.arb` →
- `app_localizations.dart` / `app_localizations_en.dart` / `app_localizations_zh.dart`

## 4. 关键数据流

### 4.1 加密发布流程

1. 富文本使用 Delta JSON 的 UTF-8 字节。桌面和 Android 的文件选择器均优先提供路径，拖放与选择共用处理逻辑。
2. [发布流程](lib/core/file_io/card_publisher.dart) 生成随机密钥或从暗号派生密钥。路径输入调用 `encryptStream`，按顺序交付分块。富文本及只有字节的输入使用内存加密。
3. [封装函数](lib/core/file_io/card_container.dart) 共用空摘要头与 HMAC 规则。路径输出先预留头部，逐块写入，最后回填带摘要的头。
4. 富文本可将完整容器经 Base64 写入 PNG 的 `tEXt` 块，关键字为 `strawhut`。先保存主文件，随机模式按选项另存 `.key`。二者可以分别取消。

### 4.2 解密阅读流程

1. [阅读器](lib/presentation/screens/reader/reader_screen.dart) 优先消费待处理字节，否则使用路由路径。文件选择和拖放走路径，相册提供图片字节。Android 二进制分享可通过本地路径或缓存路径读取。旧格式路径预检最多读取 1 KiB。
2. `.straw` 路径通过 `readStrawFileHeader` 读取头部，PNG 提取内层数据后全量解析。公开的 `meta` 可在解密前展示。
3. [共用解密流程](lib/core/file_io/card_decryption.dart) 根据头内版本选择校验。路径解密使用临时文件与 `IntegritySink`，内存解密使用 `computeHashFromChunks` 或 `computeHmacFromChunks`。
4. 验证通过后，富文本、纯文本和 Markdown 进入阅读组件。其余类型进入保存提示，直接从临时文件另存。详见[完整流程与数据生命周期](project-analysis/02-workflows.md)。

## 5. 依赖关系

- [服务提供器](lib/presentation/providers/crypto_provider.dart) 注入加密、完整性、读写、选择和草稿服务。其生命周期受 Riverpod 管理。
- [迁移提供器](lib/presentation/providers/migration_provider.dart) 组合加密、完整性和文件服务。普通发布不经过它。
- [数据模型](lib/data/models/) 记录公开头信息。原始文件名与来源类型由首块内的 [PayloadMetadata](lib/core/crypto/crypto_models/payload_metadata.dart) 承载。文件名也可能通过预填标题公开。

## 6. 项目运行方式

### 6.1 环境要求

当前 [锁文件](pubspec.lock) 要求 Dart ≥ 3.11.0 且低于 4.0.0、Flutter ≥ 3.38.4。本次使用 Flutter 3.41.9 和 Dart 3.11.5。Android 工程使用 Java 17，`minSdk` 跟随 Flutter，`targetSdk` 为 34。Windows 打包脚本使用 x64 输出目录。[平台配置和发布注意事项](project-analysis/04-engineering.md)列出签名与打包行为。

### 6.2 安装与运行

```powershell
git clone https://github.com/wuqimotou/StrawHut.git
Set-Location StrawHut
flutter pub get --enforce-lockfile
flutter devices
flutter run -d windows
```

Android 运行时将 `windows` 换成设备列表中的标识。运行测试用 `flutter test`。构建使用 `flutter build windows --release` 或 `flutter build apk --split-per-abi --release`。

### 6.3 代码生成说明

修改 Riverpod 注解后使用 `dart run build_runner build`。协议模型使用手写序列化，改动后应运行兼容性测试。

### 6.4 国际化配置

按 [l10n.yaml](l10n.yaml) 修改 `lib/l10n/arb/` 的两种语言，再执行 `flutter gen-l10n`。生成文件随源码管理。

## 7. 文件格式规范

### 7.1 .straw v2.1 二进制容器格式

```
Offset       Size       Content
────────────────────────────────────────────
0x00000000   8 bytes    Magic Bytes "STRAWHUT" (ASCII)
0x00000008   2 bytes    Format Version Major (uint16 LE) = 2
0x0000000A   2 bytes    Format Version Minor (uint16 LE) = 1 (v2.1)
0x0000000C   4 bytes    Header Size (uint32 LE), JSON Header 字节数
0x00000010   variable   JSON Header (UTF-8)
0x00000010+H variable   Encrypted Chunks
```

**版本演进：**
- v2.0 (minor=0)：GCM 无 AAD，外层无密钥 SHA-256
- v2.1 (minor=1)：GCM 绑定 AAD（chunk 序号+总数），外层 HMAC-SHA256

**兼容范围**　读取时检查二进制前缀与 JSON 头的主次版本一致，按模型版本重建校验输入。新发布和迁移统一使用 2.1。详见[版本对照](project-analysis/05-findings.md#实验-b)。

### 7.2 分块格式

```
Offset    Size       Content
────────────────────────────────────
0x00      16 bytes   Chunk IV (AES-256-GCM 初始化向量)
0x10      4 bytes    Chunk Data Size (uint32 LE), 加密数据字节数
0x14      variable   Encrypted Data (ciphertext + GCM Tag)
```

### 7.3 JSON Header 结构
以下为暗号模式的字段示意。盐与校验值使用占位文本，不能直接作为有效卡片使用。

```json
{
  "format_version": "2.1.0",
  "meta": {
    "publisher_alias": "Anonymous",
    "publish_date": "2026-05-01T12:00:00Z",
    "title": "知识卡片标题",
    "tags": ["标签1", "标签2"],
    "description": "卡片描述",
    "is_anonymous": true,
    "custom_annotations": {}
  },
  "content": {
    "encryption_algorithm": "AES-256-GCM",
    "chunk_size": 1048576,
    "total_chunks": 1,
    "original_payload_size": 1234,
    "salt": "base64_encoded_salt",
    "kdf_algorithm": "PBKDF2-HMAC-SHA256",
    "kdf_iterations": 600000
  },
  "integrity": {
    "hash": "hmac-sha256:abcdef1234567890...",
    "hash_algorithm": "HMAC-SHA256"
  }
}
```

**v2.0 vs v2.1 差异：**
- `format_version`：`2.0.0` → `2.1.0`
- `kdf_iterations` 采用文件记录值，历史默认 100000，新发布默认 600000。
- `integrity.hash`：`sha256:` 前缀 → `hmac-sha256:` 前缀
- `integrity.hash_algorithm`：`SHA-256` → `HMAC-SHA256`

### 7.4 第一分块明文格式

```
Offset       Size       Content
────────────────────────────────────
0x00         2 bytes    Metadata Length (uint16 LE)
0x02         variable   PayloadMetadata JSON (UTF-8 bytes)
0x02+M       variable   First chunk of payload data
```

---

## 8. 加密技术规范

### 8.1 加密算法

| 参数 | 值 |
|------|-----|
| 对称加密算法 | AES-256-GCM |
| 密钥长度 | 256 位 (32 字节) |
| 原生单次接口 IV | 12 字节 |
| 分块 IV 长度 | 16 字节 |
| GCM 认证标签 | 16 字节 |
| GCM AAD (v2.1) | `UTF8("STRAWHUT-V2.1-CHUNK") + u32LE(chunkIndex) + u32LE(totalChunks)` |
| 新发布的暗号派生 | PBKDF2-HMAC-SHA256，默认 600,000 次迭代 |
| 盐值长度 | 16 字节 |
| 随机数生成 | CSPRNG (Random.secure / Android SecureRandom / BCryptGenRandom) |
| 完整性哈希 (v2.0) | SHA-256（无密钥） |
| 完整性哈希 (v2.1) | HMAC-SHA256（密钥派生：`HMAC-SHA256(encKey, "STRAWHUT-V2.1-HMAC-KEY")`） |

### 8.2 原生加密架构

选择原生服务后，随机数与部分暗号派生走平台通道。`nativeEncryptChunkInIsolate` 和对应的解密函数运行 Dart 代码。不能据服务类名判定所有分块都有硬件加速。

### 8.3 分块加密策略

首块容纳两字节元数据长度、元数据和首段载荷，余块仅放载荷。`ParallelChunkProcessor` 对后续块按索引收集结果。参见[容器大小示例](project-analysis/03-formats.md)。

### 8.4 性能与取消

并行服务按核心数决定批量大小，默认上限为 8。路径发布按原顺序写出当前批次，再读取下一批。取消依赖检查点，已开始的计算可能继续至返回。见[大文件测量结果](project-analysis/05-findings.md#大文件的内存开销)。

### 8.5 本地数据

草稿保存在内存，保险库条目跨会话保留。主文件与密钥文件单独保存。解密临时文件在保存、页面销毁或生命周期变化时尝试清理。

## 9. 测试套件

项目使用 `flutter_test` 与 `mocktail`。下表列出代表性测试，完整结果与未覆盖路径见[验证记录](project-analysis/04-engineering.md)。

### 测试框架

| 组件 | 用途 |
|------|------|
| `flutter_test` | Flutter 官方测试框架 |
| `mocktail` | Mock 对象生成（替代 mockito，无需代码生成） |
| `integration_test` | 集成测试（预留） |

### 测试分类与覆盖

#### 9.1 核心加密测试 (`test/core/crypto/`)

| 测试文件 | 覆盖范围 |
|----------|----------|
| `crypto_service_test.dart` | 基础加密/解密：密钥生成、AES-256-GCM 加解密、PBKDF2 密钥派生 |
| `crypto_service_chunked_test.dart` | 分块加密/解密：多块数据加解密、分块边界处理 |
| `crypto_service_stream_test.dart` | 文件流式加解密 |
| `crypto_scenario_matrix_test.dart` | 多种模式和分块场景的往返 |
| `crypto_v21_security_test.dart` | v2.1 容器认证：AAD 加解密往返、HMAC 密钥派生、HMAC-SHA256 完整性校验、版本不兼容验证、长度字段上限、流式 v2.1 往返 |
| `decrypt_stream_cancellation_test.dart` | 解密取消：取消令牌机制、中途取消后的资源释放 |
| `fallback_crypto_service_test.dart` | 回退加密服务：原生→Dart 回退逻辑 |
| `crypto_compatibility_test.dart` | 跨平台兼容性：原生加密与 Dart 加密互操作 |
| `passphrase_strength_service_test.dart` | 暗号强度评估：强度分级逻辑 |
| `crypto_models/*_test.dart` | 加密数据模型：序列化/反序列化、边界值验证 |
| `native/native_crypto_service_test.dart` | 在可用平台运行原生服务测试，不能代替 Android 设备验证 |

#### 9.2 文件 I/O 与完整性测试 (`test/core/file_io/`, `test/core/integrity/`)

| 测试文件 | 覆盖范围 |
|----------|----------|
| `file_io_service_test.dart` | .straw 文件读写、.key 文件读写、PNG 嵌入提取、二进制格式解析 |
| `streamed_card_test.dart` | 顺序写入、路径另存、Android 通道、主文件与密钥文件结果、取消与清理 |
| `integrity_service_test.dart` | SHA-256 哈希计算、HMAC-SHA256 哈希计算、完整性校验 |
| `incremental_integrity_test.dart` | 流式/增量哈希计算 |

#### 9.3 暗号保险库测试 (`test/core/passphrase_vault/`)

| 测试文件 | 覆盖范围 |
|----------|----------|
| `passphrase_vault_service_test.dart` | 增删查、去重、容量限制、条目排序与并发操作 |
| `passphrase_entry_test.dart` | 条目模型序列化 |
| `passphrase_vault_exception_test.dart` | 异常处理 |

#### 9.4 工具类测试 (`test/core/utils/`)

| 测试文件 | 覆盖范围 |
|----------|----------|
| `memory_utils_test.dart` | 敏感数据内存清零 |
| `base64_utils_test.dart` | Base64 编解码 |
| `temp_file_manager_test.dart` | 临时文件创建/清理、安全随机文件名 |
| `date_utils_test.dart` | 日期格式化 |
| `file_size_warning_test.dart` | 大文件警告逻辑 |

#### 9.5 格式验证测试 (`test/core/validation/`)

| 测试文件 | 覆盖范围 |
|----------|----------|
| `format_validator_test.dart` | .straw/.key 格式验证、Magic Bytes 校验、版本兼容性 |

#### 9.6 数据模型测试 (`test/data/models/`)

| 测试文件 | 覆盖范围 |
|----------|----------|
| `straw_file_test.dart` | StrawFile 模型序列化/反序列化 |
| `parsed_straw_file_test.dart` | ParsedStrawFile 解析验证 |
| `straw_content_test.dart` | StrawContent 加密内容描述 |
| `key_file_test.dart` | KeyFile 密钥文件模型 |
| `format_version_test.dart` | 语义化版本号比较 |

#### 9.7 表现层测试 (`test/presentation/`)

| 测试类别 | 测试文件 | 说明 |
|----------|----------|------|
| 首页 | `home_screen_test.dart`、`action_buttons_test.dart`、`drop_zone_test.dart`、`help_dialog_test.dart` | 首页、交互、拖放、双平台中英教程 |
| 编辑器 | `editor_screen_test.dart`, `quill_editor_test.dart`, `quill_toolbar_test.dart`, `preview_panel_test.dart` | 编辑器渲染、工具栏、预览面板 |
| 阅读器 | `reader_screen_test.dart`, `meta_preview_test.dart`, `quill_viewer_test.dart` | 阅读器状态机、元数据预览、富文本查看器 |
| 发布对话框 | `shared_publish_test.dart`, `publish_dialog_test.dart`, `publish_dialog_save_test.dart`, `meta_form_test.dart`, `key_display_test.dart`, `export_options_test.dart`, `passphrase_input_test.dart`, `publish_security_notices_test.dart`, `file_size_warning_dialog_test.dart` | 发布流程交互测试 |
| 解密对话框 | `decrypt_dialog_test.dart`, `key_file_upload_test.dart`, `key_input_test.dart`, `passphrase_decrypt_input_test.dart` | 解密流程交互测试 |
| Provider | `card_provider_test.dart`, `editor_provider_test.dart`, `crypto_provider_test.dart`, `theme_provider_test.dart`, `locale_provider_test.dart`, `passphrase_vault_provider_test.dart` | 状态管理单元测试 |

#### 9.8 运行测试

```bash
# 运行所有单元测试
flutter test

# 运行指定测试文件
flutter test test/core/crypto/crypto_service_test.dart

# 运行加密相关全部测试
flutter test test/core/crypto/

# 生成覆盖率报告
flutter test --coverage
```

---

## 10. 原生平台代码

### 10.1 Android 原生代码

#### CryptoPlugin.kt — Android 原生加密插件

[文件路径](android/app/src/main/kotlin/com/strawhut/strawhut/CryptoPlugin.kt)

通过 `MethodChannel`（通道名 `com.strawhut.crypto`）向 Flutter 层暴露 Android 原生加密能力：

| 方法 | 说明 |
|------|------|
| `generateKey` | 使用 `SecureRandom` 生成 32 字节 AES-256 密钥 |
| `encrypt` | AES-256-GCM 加密，使用 Android `Cipher` API，输出 `ciphertext + GCM Tag(16B)` |
| `decrypt` | AES-256-GCM 解密，支持 12/16 字节 IV 向后兼容，`AEADBadTagException` 单独处理 |
| `deriveKey` | PBKDF2-HMAC-SHA256 密钥派生，优先使用 `AndroidOpenSSL` Provider，不可用时回退默认 Provider |

平台通道提供的单次 AES 接口与 v2.1 的 Dart 分块实现应分别验证。

#### MainActivity.kt — Android 主 Activity 与文件保存

[文件路径](android/app/src/main/kotlin/com/strawhut/strawhut/MainActivity.kt)

`MethodChannel` 通道 `com.strawhut.strawhut/file_saver` 提供以下方法。

| 方法 | 说明 |
|------|------|
| `readSharedContent` | 接收内容 URI。分享的二进制卡片写入应用缓存，返回文件路径 |
| `copyToStorage` | 原生线程从本地路径分段复制到目标存储 |
| `saveToDownloads` | 将普通文件写入下载目录 |
| `saveToPictures` | 保存 PNG 图片到相册目录 |
| `saveMediaToAlbum` | 根据 MIME 类型自动选择保存路径（图片→Pictures, 视频→Movies, 音频→Music） |

**平台适配：**
- Android 10 及以上通过 `MediaStore` 写入，使用 `IS_PENDING` 管理可见性。
- Android 9 及以下按公共目录写入，路径复制使用临时文件和重命名。

**插件注册：** 在 `configureFlutterEngine()` 中通过 `flutterEngine.plugins.add(CryptoPlugin())` 注册原生加密插件。

### 10.2 Windows 原生代码

#### main.cpp — Windows 应用入口

[文件路径](windows/runner/main.cpp)

- 根据入口中的窗口尺寸常量创建居中的 Win32 窗口
- 初始化 COM 运行时（`CoInitializeEx`）
- 标准 Windows 消息泵（`GetMessage` → `TranslateMessage` → `DispatchMessage`）
- 控制台附加：调试模式下自动附加到父进程控制台或创建新控制台

#### flutter_window.cpp — Flutter 窗口集成

[文件路径](windows/runner/flutter_window.cpp)

- 继承 `Win32Window`，创建 `FlutterViewController` 管理 Flutter 引擎
- 注册 Flutter 插件（`RegisterPlugins`）
- 首帧渲染完成后显示窗口（`SetNextFrameCallback`）
- 处理 `WM_FONTCHANGE` 消息以支持系统字体变更时重新加载

#### win32_window.cpp — Win32 窗口管理

[文件路径](windows/runner/win32_window.cpp)

- 窗口类注册（`WindowClassRegistrar` 单例模式）
- 高 DPI 支持：`EnableNonClientDpiScaling` + `WM_DPICHANGED` 处理
- 沉浸式暗色模式：读取注册表 `AppsUseLightTheme`，通过 `DwmSetWindowAttribute` 设置窗口标题栏主题
- 窗口生命周期管理：`WM_DESTROY` → `PostQuitMessage`，引用计数自动注销窗口类

#### utils.cpp — Windows 工具函数

[文件路径](windows/runner/utils.cpp)

- `CreateAndAttachConsole()`：调试控制台创建
- `GetCommandLineArguments()`：UTF-16 → UTF-8 命令行参数转换
- `Utf8FromUtf16()`：宽字符到 UTF-8 字符串转换

#### windows_crypto_ffi.dart — BCrypt FFI 绑定

[文件路径](lib/core/crypto/native/windows_crypto_ffi.dart)

通过 `dart:ffi` 直接调用 Windows CNG (Cryptography Next Generation) API：

| 方法 | 对应 Windows API | 说明 |
|------|-----------------|------|
| `generateRandom()` | `BCryptGenRandom` | 系统随机字节 |
| `encryptAesGcm()` | `BCryptEncrypt` | AES-256-GCM 加密，输出 ciphertext + 16B GCM Tag |
| `decryptAesGcm()` | `BCryptDecrypt` | AES-256-GCM 解密，自动验证 GCM 标签 |
| `deriveKeyPBKDF2()` | `BCryptDeriveKeyPBKDF2` | PBKDF2-HMAC-SHA256 密钥派生（需 Win10 19041+） |

**关键设计决策：**
- 使用 `Arena` 自动管理 native 内存生命周期，避免内存泄漏
- 动态计算 `BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO` 结构体大小，兼容 x64/x86 平台
- 通过 `RtlGetVersion` 检测真实 Windows 版本（不受应用程序兼容性清单影响）
- 延迟加载 DLL：仅在首次访问时初始化，非 Windows 平台不触发加载
- 每次调用重新分配和释放 native 资源，不缓存任何指针

### 10.3 原生加密通道架构

```
Dart 层 (Flutter)
  │
  ├── Android: MethodChannelCryptoChannel
  │   └── MethodChannel("com.strawhut.crypto")
  │       └── CryptoPlugin.kt (SecureRandom / javax.crypto)
  │
  └── Windows: FfiCryptoChannel
      └── dart:ffi → bcrypt.dll
          └── WindowsCryptoFfi (BCrypt/CNG API)
```

## 11. 完整依赖清单

[pubspec.yaml](pubspec.yaml) 维护直接依赖和开发依赖约束，[pubspec.lock](pubspec.lock) 记录实际解析版本。下表按用途导航，升级时以这两个文件和 `flutter pub deps` 的输出为准。

| 关注点 | 重点检查 |
| --- | --- |
| 编辑和阅读 | flutter_quill、flutter_quill_extensions、flutter_markdown、image。音视频与 PDF 相关包已声明，当前阅读器仍显示保存提示 |
| 文件与平台 | file_picker、desktop_drop、path_provider、image_picker、receive_sharing_intent、media_scanner、flutter_secure_storage |
| 状态与页面 | flutter_riverpod、riverpod_annotation、go_router、flutter_svg、flutter_localizations |
| 加密与摘要 | encrypt、pointycastle、crypto、ffi |
| 工具与验证 | build_runner、riverpod_generator、very_good_analysis、mocktail、flutter_test |
