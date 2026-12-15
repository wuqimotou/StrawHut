# 06　P0、P1 回归与设备复核

[返回索引](README.md) · [问题与修复依据](05-findings.md)

## 复跑方法

测试代码已经纳入仓库。准备好 [Flutter 环境](04-engineering.md) 后，从项目根目录运行以下命令。

```powershell
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub test/core/migration/card_roundtrip_test.dart test/app/share_navigation_test.dart test/app/routes_test.dart
flutter test --no-pub -r expanded
flutter build apk --debug --no-pub
```

本次在 Windows 临时副本上完成静态分析、全量测试与 APK 调试构建。自动化使用测试目录和合成数据，不需要用户卡片。

## A 旧 JSON 迁移

[迁移与格式测试](../test/core/migration/card_roundtrip_test.dart)参考历史提交 `7c943f1` 的 v1.1 发布方式，用原有 JSON 字段、单块密文和空摘要序列化规则生成样本。随机密钥模式也保留盐，暗号模式使用文件记录的 100,000 次派生参数。

- 检测带 BOM 和空白的旧 JSON。PNG 中的旧 JSON 也应交给迁移流程。
- 错误凭据不应产生输出。选择原件作为目标应失败，原件字节不变。
- 成功后重新读取 v2.1 文件，核对元数据、派生参数、HMAC 和正文。
- 注入回读失败，确认服务返回失败并清理本次新建的桌面副本。

## B 二进制版本兼容

同一测试文件按历史布局独立拼接 v2.0 和 v2.1 多分块容器。参考提交 `1ace595` 的 v2.0 版本前缀。对照样本不调用生产头部编码器生成预期字节。

测试比较写出字节、空摘要 JSON 头、正文、内存分块重算、文件重算与流式解密期间的增量校验值。两个版本均需全部相符。

## C 分享导航上下文

[分享导航测试](../test/app/share_navigation_test.dart)使用真实应用与路由器，模拟 Android 分享插件、内容 URI 通道和文件解析结果。两组用例互换冷启动与前台接收的文件类型。

- 冷启动后只打开一次阅读页，显示目标卡片。
- 较早的慢读取在第二次分享后完成，最终仍显示最新卡片，且只留一个解密弹窗。
- 多文件只处理首项，无法读取时出现提示。旧 JSON 打开迁移弹窗，取消后回到首页，待处理字节已清空。
- [本地文件测试](../test/core/migration/card_roundtrip_test.dart)另用没有扩展名的真实临时文件验证路径、文件 URI 和 PNG 签名识别。

## D 大文件与双端流程

```powershell
flutter test --no-pub test/core/file_io/streamed_card_test.dart test/presentation/dialogs/publish_dialog/shared_publish_test.dart test/presentation/dialogs/decrypt_dialog/decrypt_dialog_test.dart
```

- [分块读写测试](../test/core/file_io/streamed_card_test.dart)使用真实临时文件。分别用 Dart 和原生服务的分块实现写入，再用内存及路径解密验证正文。原生服务的分块计算在 Dart 隔离区内执行。
- 取消保存、写入中途取消、已有目标、同名源文件、复制失败、密钥文件导出失败或取消、校验不匹配和解密取消均有独立断言。Android 复制通道使用模拟调用，验证传递路径及缓存所有权。
- [双端发布组件测试](../test/presentation/dialogs/publish_dialog/shared_publish_test.dart)使用真实发布界面与可控的加密和保存替身。分别模拟 Windows 与 Android 主文件保存取消、保留草稿、重试和显示密钥。

## E 内存测量

在项目根目录运行以下 PowerShell 命令。每次启动独立进程，创建指定大小的临时文件，测试结束后清理。请为 200 MiB 对照组预留足够的可用内存和磁盘空间。

```powershell
foreach ($size in 10, 50, 200) {
  foreach ($buffered in 'true', 'false') {
    flutter test --no-pub -r expanded --dart-define=MIB=$size --dart-define=BUFFERED=$buffered tool/measure_card_io_test.dart
  }
}
```

`BUFFERED=true` 用当前兼容接口重现原来的整份组装方式。`false` 执行路径分块写入。每 20 毫秒采样一次 `ProcessInfo.currentRss`，整份组装完成和操作结束时另行采样。输出的 `deltaMiB` 是峰值减去起始值。[结果与限制](05-findings.md#大文件的内存开销)

## 设备复核

以下项目尚未在真机上验证。

1. 在 Windows 和 Android 上，用旧版客户端导出的随机密钥、暗号及 PNG 卡片分别验证。保留原件，关闭应用后从文件管理器重新打开副本，比对标题、标签和正文。
2. Android 分别从文件管理器、相册和其他应用打开或分享卡片，重复冷启动、前台分享、在解密弹窗中切换卡片和多文件分享。检查提示、文件名称与最终显示的卡片。
3. 在下载目录查找迁移副本，测试系统拒绝访问、保存取消和空间不足。失败时应保留原件且不能提示验证成功。
4. 两端分别选取 200 MiB 附件，发布时中途取消一次，再重试并取消可选密钥导出。检查输入是否保留、主文件能否用结果页密钥打开、另存附件与原件是否一致，以及是否残留临时文件。
5. 在 Android 上分别从本地目录和第三方文件提供器选择大文件，记录峰值内存、缓存占用和取消耗时。切换前后台、模拟可用空间不足，确认失败提示和缓存清理。
