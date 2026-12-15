# 🌾 StrawHut

[English](#english) · [中文](#中文) · [Releases](https://github.com/wuqimotou/StrawHut/releases/latest) · [开发文档](CODE_WIKI.md) · [项目分析](project-analysis/README.md)

**Let knowledge flow securely between people.**

让知识在人与人之间安全地传递。

## English

StrawHut is a Flutter app for Windows and Android. Create an encrypted rich-text card or package a local file, then share the saved file using a channel of your choice. Encryption and decryption run on the device. No StrawHut account or hosting service is required.

**Opening older cards** — Open v2.0 cards directly. For legacy JSON cards, enter the original Base64 key or passphrase to save a verified v2.1 copy. Keep the original. Android saves copies in Downloads. If you share several files to StrawHut, only the first opens. See [compatibility tests](project-analysis/05-findings.md).

### Create, share and open

1. Select **发布知识卡片** on the home screen. Choose **富文本编辑** to write rich text or **直接加密文件** to select a file. Review the public title, description, tags and publisher alias.
2. Choose a random key or a passphrase. For a random key, copy the key or select the optional `.key` export and check that it was saved. Keep the key separate from the card. Passphrase mode uses the same passphrase at both ends.
3. Save the card, then send the saved file. For PNG, send the original file. A screenshot or re-encoded image may retain the cover while losing the encrypted card.
4. Select **解密知识卡片** and open the card. Enter or import the key, or enter a passphrase or select one from the local vault. After verification you can read rich text, UTF-8 text and Markdown. Save other files to open in another app.

| Output | Contents | When to use |
| --- | --- | --- |
| `.straw` | Binary container with a public header and encrypted chunks | Rich text or a local file |
| `.png` | A cover with the full encrypted container in PNG metadata | Rich text only |
| `.key` | A separate JSON file containing the Base64-encoded key | Optional in random key mode |

### Local data and limits

- Anonymous mode substitutes the publisher alias. The title, tags, date, description and cover remain visible. A file name may prefill the title.
- Drafts stay in memory. Saved files remain at their destinations. The optional vault keeps up to 10 passphrases in device secure storage. Decryption can create temporary plaintext files that the app attempts to remove.
- Rich text can contain external image URLs. A linked image may need network access to display. Use local images when the card needs to travel with its contents.
- Standard v2.1 publishing uses AES-256-GCM with 16-byte chunk IVs and an HMAC-SHA256 container check. New passphrase cards default to 600,000 PBKDF2-HMAC-SHA256 iterations. The reader uses the count in the file.
- Local files are encrypted and written in chunks. Keep enough free disk space for temporary files and the final output. Rich text, PNG cards and legacy JSON migration can still load the full contents into memory.

## 中文

StrawHut 是一款运行在 Windows 和 Android 上的 Flutter 应用，可将富文本或本地文件制作成加密卡片。加解密在设备上完成，无需注册账号或使用托管服务。应用中的“发布”会生成本地文件，分享渠道由你选择。

**旧卡片可以直接从阅读入口打开。** v2.0 文件按原版本校验。遇到旧 JSON 卡片时，输入原 Base64 密钥或暗号即可另存为 v2.1 副本。应用会回读验证副本并保留原件。Android 将副本保存到下载目录。一次分享多个文件给应用时只打开第一项。详见[兼容性测试](project-analysis/05-findings.md)。

### 创建、分享和阅读

1. 点击首页的**发布知识卡片**，选择**富文本编辑**或**直接加密文件**。在发布界面检查公开的标题、描述、标签和发布者代号。
2. 选择随机密钥或协商暗号。随机模式可复制密钥，也可勾选导出 `.key` 文件并确认保存成功。请将密钥和卡片分开发送。暗号模式需要双方使用同一暗号。
3. 保存并分享卡片。选择 PNG 时请发送原始文件。截图、压缩或重新编码可能保留封面，却丢失卡片数据。
4. 点击**解密知识卡片**选择文件。输入密钥或导入 `.key`，也可按卡片类型输入暗号或从保险库选择。校验通过后可阅读富文本、UTF-8 文本和 Markdown。其他类型请保存后使用对应应用打开。

| 输出 | 内容 | 适用场景 |
| --- | --- | --- |
| `.straw` | 公开文件头与加密分块组成的二进制容器 | 富文本、本地文件 |
| `.png` | 封面图片，元数据中保存完整加密容器 | 仅富文本 |
| `.key` | 含 Base64 密钥的独立 JSON 文件 | 随机密钥模式可选导出 |

### 本地数据与使用限制

- 匿名模式替换发布者代号。标题、标签、日期、描述和封面仍可见。直接加密文件时，请检查根据文件名预填的标题。
- 草稿仅在内存中保留。主动保存的文件留在目标位置。暗号保险库使用设备安全存储，最多保留 10 条暗号。解密可能产生临时明文文件，应用会尝试清理。
- 富文本支持外部图片地址，显示此类图片可能需要网络。需要随卡片携带图片时，请插入本地图片。
- 普通 v2.1 发布使用 AES-256-GCM，分块 IV 为 16 字节，容器使用 HMAC-SHA256 校验。新暗号卡片默认使用 PBKDF2-HMAC-SHA256 迭代 600,000 次，读取时采用文件记录的次数。
- 本地文件按块加密和写入，非文本附件可从临时文件直接另存。请为临时文件和最终输出预留磁盘空间。富文本、PNG 卡片和旧 JSON 迁移仍可能将全部内容载入内存。

## Downloads and builds / 下载与构建

[GitHub Releases](https://github.com/wuqimotou/StrawHut/releases/latest) · [Build guide / 构建与验证](project-analysis/04-engineering.md)

| Platform / 平台 | Packaging / 打包方式 |
| --- | --- |
| Windows x64 | Extract the entire ZIP before running `strawhut.exe`. 请解压整个 ZIP，保留配套文件。 |
| Android | Choose the APK for your device ABI. 请按设备架构选择 APK。`minSdk` follows the Flutter SDK used for the build，最低版本以实际安装包为准。 |

Source version / 源码版本 `1.3.0+7` · [pubspec.yaml](pubspec.yaml) · [MIT License](LICENSE)

Use StrawHut lawfully and respect others’ privacy. 请依法使用，尊重他人隐私。
