import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:strawhut/l10n/l10n.dart';
import 'package:strawhut/presentation/screens/home/widgets/help_dialog.dart';

void main() {
  for (final locale in const [Locale('zh'), Locale('en')]) {
    testWidgets(
      'HelpDialog explains PNG metadata and optional key export ($locale)',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const HelpDialog(),
          ),
        );
        await tester.pumpAndSettle();

        final chinese = locale.languageCode == 'zh';
        expect(
          find.textContaining(chinese ? 'PNG 元数据' : 'PNG metadata'),
          findsOneWidget,
        );
        expect(
          find.textContaining(chinese ? '勾选导出 .key' : 'choose to export a .key'),
          findsOneWidget,
        );
        expect(find.text(chinese ? '我知道了' : 'Got it'), findsOneWidget);
        expect(
          find.byType(AppBar),
          defaultTargetPlatform == TargetPlatform.android
              ? findsOneWidget
              : findsNothing,
        );
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.windows,
      }),
    );
  }
}
