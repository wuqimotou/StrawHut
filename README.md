# StrawHut

把笔记或文件做成加密卡片，通过你常用的聊天工具或网盘分享。收件人用密钥或暗号打开。加解密在本机完成，无需注册。

[下载 v1.4.0](https://github.com/wuqimotou/StrawHut/releases/tag/v1.4.0) · [快速上手](#快速上手) · [English](#english)

## 选择安装包

| 设备 | 下载 |
| --- | --- |
| Windows 64 位 | [安装程序](https://github.com/wuqimotou/StrawHut/releases/download/v1.4.0/StrawHut_1.4.0_x64.exe) 或 [免安装 ZIP](https://github.com/wuqimotou/StrawHut/releases/download/v1.4.0/StrawHut_1.4.0_x64.zip)，解压整个文件夹后运行 `strawhut.exe` |
| 大多数 Android 手机和平板 | [ARM64 APK](https://github.com/wuqimotou/StrawHut/releases/download/v1.4.0/StrawHut_1.4.0_arm64-v8a.apk) |
| 较旧的 32 位 ARM 设备 | [ARMv7 APK](https://github.com/wuqimotou/StrawHut/releases/download/v1.4.0/StrawHut_1.4.0_armeabi-v7a.apk) |
| x86_64 安卓设备或模拟器 | [x86_64 APK](https://github.com/wuqimotou/StrawHut/releases/download/v1.4.0/StrawHut_1.4.0_x86_64.apk) |

## 快速上手

1. **制作**　点「发布知识卡片」，编辑图文或选择本地文件。标题、描述、标签和封面公开可见，请勿填写敏感信息。
2. **分享**　选择随机密钥或约定的暗号，保存卡片。随机密钥请复制或导出为 `.key` 文件，**与卡片分开发送**。
3. **打开**　点「解密知识卡片」，选择卡片，输入暗号、粘贴密钥或导入 `.key`。图文、文本和 Markdown 可直接阅读，其他附件保存后打开。

通常使用 `.straw`。图文也能保存为 PNG，**请发送原文件**，截图或压缩可能丢失加密内容。旧版 JSON 卡片用原密钥或暗号打开后可另存为新版副本。

## English

StrawHut encrypts notes and files on your Windows PC or Android device. No account is required. [Download v1.4.0](https://github.com/wuqimotou/StrawHut/releases/tag/v1.4.0) and choose Windows x64 or the APK for your device. Most Android phones use ARM64.

Create a card, save it, and send the original file. Share the key or passphrase separately. The recipient opens the card in StrawHut and enters the passphrase or imports the key. Titles, descriptions, tags and covers are public. Send PNG cards as original files to preserve their contents.

---

[构建与测试](project-analysis/04-engineering.md) · [开发文档](CODE_WIKI.md) · [项目分析](project-analysis/README.md) · [MIT License](LICENSE)
