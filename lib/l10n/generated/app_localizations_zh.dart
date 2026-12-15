// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'StrawHut';

  @override
  String get newCard => '新建知识卡片';

  @override
  String get openCard => '打开知识卡片';

  @override
  String get publish => '发布';

  @override
  String get decrypt => '解密';

  @override
  String get cancel => '取消';

  @override
  String get title => '标题';

  @override
  String get publisherAlias => '发布者代号';

  @override
  String get description => '描述';

  @override
  String get tags => '标签';

  @override
  String get anonymousMode => '匿名模式';

  @override
  String get copyKey => '复制密钥';

  @override
  String get exportKeyFile => '导出 .key 文件';

  @override
  String get integrityError => '文件可能被篡改';

  @override
  String get encryptionModeLabel => '加密模式';

  @override
  String get randomKeyMode => '随机密钥模式（推荐）';

  @override
  String get randomKeyModeDesc => '系统自动生成高强度随机密钥';

  @override
  String get negotiatedKeyMode => '协商密钥模式';

  @override
  String get negotiatedKeyModeDesc => '通过暗号派生密钥，适合口头分享';

  @override
  String get passphraseLabel => '加密暗号';

  @override
  String get passphraseHint => '请输入加密暗号';

  @override
  String get passphraseConfirmLabel => '再次输入暗号（确认）';

  @override
  String get passphraseConfirmHint => '请再次输入暗号';

  @override
  String get passphraseMismatch => '两次输入的暗号不一致';

  @override
  String get passphraseStrengthLabel => '暗号强度';

  @override
  String get strengthStrong => '强';

  @override
  String get strengthMedium => '中';

  @override
  String get strengthWeak => '弱';

  @override
  String get strengthVeryWeak => '极弱';

  @override
  String get strengthVeryWeakDetail => '暗号过短，至少需要 8 个字符';

  @override
  String get passphraseWeakWarning => '当前暗号强度较弱，存在被暴力破解的风险';

  @override
  String get passphraseWeakSuggestion => '建议将暗号延长至 12 个字符以上，并混合使用字母、数字和符号';

  @override
  String get passphraseWeakConfirm => '您确定要继续使用该暗号吗？';

  @override
  String get weakPassphraseTitle => '暗号强度警告';

  @override
  String get backToEdit => '返回修改';

  @override
  String get confirmContinue => '确认继续';

  @override
  String get decryptPassphraseLabel => '请输入加密暗号';

  @override
  String get decryptPassphraseRequired => '请输入暗号后再解密';

  @override
  String get decryptPassphraseHint => '请与创作者确认暗号内容';

  @override
  String get decryptPassphraseInfo => '此知识卡片通过暗号加密';

  @override
  String get passphraseSecurityNote => '请妥善保管暗号，遗忘后无法找回内容';

  @override
  String get passphraseStrengthRequirement => '建议使用 12 个以上字符，包含字母、数字和符号，以提高安全性';

  @override
  String get passphraseShareNote => '请将暗号告知接收者，接收者需要输入相同暗号才能解密。';

  @override
  String get strawSavedToDownloads => '知识卡片已保存到下载文件夹';

  @override
  String get pngSavedToPhotos => '卡片图片已保存到相册';

  @override
  String get keyExportSaved => '密钥文件已保存。';

  @override
  String get keyExportCancelled => '已取消导出密钥文件，请另行保管下方密钥。';

  @override
  String get keyExportFailed => '卡片已保存，但密钥文件导出失败。请复制并保管下方密钥。';

  @override
  String get keySavedToDownloads => '密钥文件已保存到下载文件夹';

  @override
  String publishSavedToPath(String path) {
    return '发布成功！文件已保存至：$path';
  }

  @override
  String publishFailed(String error) {
    return '发布失败：$error';
  }

  @override
  String get publishSuccessTitle => '发布成功';

  @override
  String get publishSuccessMessage => '知识卡片已成功发布！';

  @override
  String get filePathLabel => '文件路径：';

  @override
  String get unknownValue => '未知';

  @override
  String get done => '完成';

  @override
  String get shareAsOriginalImage => '请以原图方式发送，否则接收方无法解密';

  @override
  String get pngOriginalImageConfirmTitle => '原图发送提醒';

  @override
  String get pngOriginalImageConfirmBody =>
      '加密卡片保存在 PNG 元数据中。请发送原始 PNG 文件。压缩、转格式或截图可能丢失卡片，即使封面仍能显示。继续发布吗？';

  @override
  String get confirmPublish => '确认发布';

  @override
  String get sharePngCard => '分享卡片';

  @override
  String get vaultTitle => '暗号保险库';

  @override
  String get vaultEmptyTitle => '暗号保险库为空';

  @override
  String get vaultEmptyDesc => '保存常用暗号后，可在解密界面直接选择，无需再次输入';

  @override
  String get vaultAddButton => '添加暗号';

  @override
  String get vaultClearAllButton => '清除全部暗号';

  @override
  String vaultCountLabel(int count) {
    return '已保存 $count/10 条暗号';
  }

  @override
  String get vaultSecurityNote => '暗号保存在本设备的安全存储中。你可以在保险库中选择、删除或清空已保存的暗号。';

  @override
  String get addPassphraseTitle => '添加暗号';

  @override
  String get passphraseLabelField => '备注名称';

  @override
  String get passphraseLabelHint => '例如：团队暗号';

  @override
  String get savePassphraseWarning => '保存后，关闭应用仍会保留此暗号。请确认你愿意在这台设备上保存它。';

  @override
  String get savePassphraseConfirm => '我已了解风险，同意保存';

  @override
  String get confirmSave => '确认保存';

  @override
  String get vaultFull => '保险库已满，请删除后重试';

  @override
  String get duplicatePassphrase => '该暗号已保存';

  @override
  String get passphraseTooWeak => '暗号强度不足，至少需要 8 个字符';

  @override
  String get deletePassphraseTitle => '确认删除';

  @override
  String deletePassphraseMessage(String label) {
    return '确定要删除暗号\"$label\"吗？删除后，解密时需重新输入或选择其他暗号。';
  }

  @override
  String get clearAllTitle => '清除全部暗号';

  @override
  String get clearAllWarning => '此操作将删除所有已保存的暗号，且不可撤销。';

  @override
  String get clearAllConfirmInput => '请输入 DELETE 以确认';

  @override
  String get saveAfterDecrypt => '解密后保存此暗号到保险库';

  @override
  String passphraseDefaultLabel(int n) {
    return '暗号 #$n';
  }

  @override
  String vaultEntryCount(int count) {
    return '$count 条暗号';
  }

  @override
  String get vaultTooltip => '暗号保险库';

  @override
  String get delete => '删除';

  @override
  String get clearAll => '清除全部';

  @override
  String get selectFromVault => '从保险库选择';

  @override
  String get selectFromVaultDesc => '从已保存的暗号中选择';

  @override
  String get selectPassphraseTitle => '选择暗号';

  @override
  String get vaultEmptySelectHint => '保险库为空，请先添加暗号';

  @override
  String get saveAfterPublish => '保存暗号到保险库？';

  @override
  String get saveAfterPublishDesc => '您刚刚使用的暗号不在保险库中。保存后，下次加密或解密时可快速使用。';

  @override
  String get skipSave => '跳过';

  @override
  String get savePassphraseAction => '保存暗号';

  @override
  String usedCount(int count) {
    return '使用 $count 次';
  }

  @override
  String get contentSource => '内容来源';

  @override
  String get editorContent => '编辑器内容';

  @override
  String get uploadFile => '上传文件';

  @override
  String get selectFile => '选择文件';

  @override
  String get dragFileHere => '拖拽文件到此处或点击选择';

  @override
  String get anyFileType => '支持任意类型文件';

  @override
  String selectedFile(String fileName, String fileSize) {
    return '已选择：$fileName（$fileSize）';
  }

  @override
  String get removeFile => '移除';

  @override
  String get fileSizeHint => '文件较大，加密可能需要数秒至十余秒，是否继续？';

  @override
  String get fileSizeWarning => '文件较大，加密和解密可能需要较长时间，建议在性能较好的设备上操作。是否继续？';

  @override
  String get fileSizeStrongWarning => '文件非常大，加密和解密耗时较长，内存占用较高，可能导致低端设备卡顿。是否继续？';

  @override
  String get fileSizeSevereWarning =>
      '文件极大，加密和解密耗时可能很长，可能占用大量内存和存储空间。强烈建议分割文件后再加密。是否仍要继续？';

  @override
  String get saveFile => '保存文件';

  @override
  String get saveToLocale => '保存到本地';

  @override
  String get viewSource => '查看源码';

  @override
  String get renderView => '渲染视图';

  @override
  String get contentTooLong => '内容过长，建议保存为文件查看完整内容';

  @override
  String get imageLoadFailed => '图片加载失败';

  @override
  String audioLoadFailed(String error) {
    return '音频加载失败：$error';
  }

  @override
  String videoLoadFailed(String error) {
    return '视频加载失败：$error';
  }

  @override
  String get saveAudio => '保存音频';

  @override
  String get saveVideo => '保存视频';

  @override
  String get savePdf => '保存PDF';

  @override
  String get cannotPreview => '此文件类型无法直接预览，请保存后使用对应程序打开。';

  @override
  String get saveToLocal => '保存到本地';

  @override
  String fileSize(String size) {
    return '文件大小：$size';
  }

  @override
  String fileType(String type) {
    return '文件类型：$type';
  }

  @override
  String get legacyKeyLabel => '原密钥（Base64）';

  @override
  String get migrationOutputError => '无法保存或验证新卡片。请选择未使用的文件名，并检查存储空间。';

  @override
  String get migrationInputError => '无法解密旧卡片。请检查密钥或暗号以及文件内容。';

  @override
  String get cardReadFailed => '无法读取卡片，请确认文件完整且格式受支持。';

  @override
  String get shareReadFailed => '无法读取分享的文件，请重新分享或从首页打开。';

  @override
  String get firstSharedOnly => '一次只能打开一张卡片，已选择第一个文件。';

  @override
  String get migrationDownloads => '下载目录';

  @override
  String get migrationTitle => '迁移旧版文件';

  @override
  String get migrationSuccess => '新卡片已保存并通过回读验证。请使用原密钥或暗号打开。';

  @override
  String migrationFailed(String error) {
    return '迁移失败：$error';
  }

  @override
  String get oldFormatDetected => '此文件为旧版格式，需要迁移后才能查看。是否立即迁移？';

  @override
  String get migrateNow => '立即迁移';

  @override
  String get exportFormatStraw => '仅 .straw';

  @override
  String get strawFormatOnly => '文件加密模式仅支持 .straw 格式';

  @override
  String get legacyFileFormatTitle => '旧版文件格式';

  @override
  String get legacyFileFormatMessage => '输入原密钥或暗号，将旧卡片另存为 v2.1 文件。原文件保持不变。';

  @override
  String get legacyFileMigrationRequired => '已返回首页，原文件未修改。';

  @override
  String get migrate => '迁移';

  @override
  String get migrateLegacyFile => '迁移旧版文件';

  @override
  String get migrateLegacyFileDescription => '选择旧版 .straw 文件并将其迁移到新格式';

  @override
  String get selectLegacyFile => '选择旧版文件';

  @override
  String get notOldFormat => '该文件不是旧版格式，无需迁移';

  @override
  String get migrationKeyRequired => '请输入密钥';

  @override
  String get performMigration => '执行迁移';

  @override
  String get contentSourceLabel => '内容来源';

  @override
  String get editorContentLabel => '编辑器内容';

  @override
  String get fileUploadLabel => '上传文件';

  @override
  String get wrongPassphrase => '暗号不正确';

  @override
  String get wrongKey => '密钥不正确';

  @override
  String get errFileNotFound => '找不到加密文件';

  @override
  String get errInvalidFileFormat => '加密文件格式无效';

  @override
  String get errEmptyChunks => '加密文件不包含数据分块';

  @override
  String get errMetadataTruncated => '加密文件的元数据不完整';

  @override
  String get errFirstChunkTooSmall => '首个加密数据分块不完整';

  @override
  String get errInvalidSaltLength => '加密文件中的盐值长度无效';

  @override
  String get errDecryptStreamFailed => '无法解密此加密文件';

  @override
  String get errMetadataTooLarge => '加密文件的元数据过大';

  @override
  String get errChunkSizeTooSmall => '加密文件使用了无效的分块大小';

  @override
  String get errKeyDerivationFailed => '无法使用此暗号派生解密密钥';

  @override
  String get errInvalidKeyLength => '解密密钥长度无效';

  @override
  String get errUnknown => '发生未知解密错误';

  @override
  String get errDecryptGeneric => '解密失败，请检查文件和凭据后重试';

  @override
  String get errKeyRequired => '请输入密钥或上传 .key 文件';

  @override
  String get errInvalidKeyFormat => '密钥不是有效的 Base64 数据';

  @override
  String get verifying => '校验中...';

  @override
  String get returnHome => '返回首页';

  @override
  String get guideTitle => '使用教程';

  @override
  String get guideDone => '我知道了';

  @override
  String get guideRepository => 'GitHub 仓库';

  @override
  String get guideCreateTitle => '1. 创建知识卡片';

  @override
  String get guideCreateBody =>
      '点击首页的“发布知识卡片”，选择“富文本编辑”或“直接加密文件”。编辑完成后点击“发布”。在发布界面确认标题、发布者代号、描述和标签。';

  @override
  String get guideKeyTitle => '2. 选择加密模式';

  @override
  String get guideKeyBody =>
      '随机密钥模式会生成密钥。请复制密钥，或勾选导出 .key 文件并确认已保存。密钥与卡片请分开发送。\n协商密钥模式使用双方约定的暗号。暗号至少需要 8 个字符，且须通过强度检查。';

  @override
  String get guideFormatTitle => '3. 保存和分享';

  @override
  String get guideFormatBody =>
      '两种来源都可以保存为 .straw。富文本还可以保存为 PNG。加密卡片存放在 PNG 元数据中，请发送原文件，避免压缩、转格式或截图。';

  @override
  String get guideOpenTitle => '4. 打开知识卡片';

  @override
  String get guideOpenBody =>
      '点击“解密知识卡片”，选择 .straw 或原始 PNG。输入密钥、导入 .key 文件，或输入暗号、从保险库选择暗号。校验通过后，可阅读富文本、文本和 Markdown。其他文件请保存后打开。';

  @override
  String get guideVaultTitle => '5. 暗号保险库';

  @override
  String get guideVaultBody =>
      '通过首页的保险库图标管理暗号。保险库使用本设备的安全存储，最多保留 10 条暗号。关闭应用后仍会保留已保存的暗号。';

  @override
  String get guidePrivacyTitle => '6. 数据与隐私';

  @override
  String get guidePrivacyBody =>
      '加解密在本机完成。匿名模式只替换发布者代号，标题、标签和描述仍然可见。草稿只在内存中保留，解密时可能产生临时明文文件。你导出的文件会保留在保存位置。';
}
