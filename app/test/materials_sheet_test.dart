import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:campus_repair/core/api_client.dart';
import 'package:campus_repair/core/models.dart';
import 'package:campus_repair/core/theme.dart';
import 'package:campus_repair/features/worker/materials_sheet.dart';

const materials = [
  MaterialInfo(id: 1, name: 'LED 灯管', unit: '根'),
  MaterialInfo(id: 2, name: '水龙头', unit: '个'),
  MaterialInfo(id: 3, name: '加长绝缘电线与配套连接器', unit: '米'),
  MaterialInfo(id: 4, name: '密封胶带', unit: '卷'),
  MaterialInfo(id: 5, name: '插座面板', unit: '个'),
  MaterialInfo(id: 6, name: '门锁', unit: '把'),
];

Future<void> openSheet(
  WidgetTester tester, {
  List<MaterialInfo> inventory = materials,
  Future<void> Function(List<Map<String, int>>)? submit,
  double scale = 1,
  Size size = const Size(390, 780),
  double topInset = 44,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewPadding = FakeViewPadding(top: topInset, bottom: 24);
  tester.view.padding = FakeViewPadding(top: topInset, bottom: 24);
  addTearDown(tester.view.reset);
  var theme = buildTheme();
  if (Platform.environment['UI_PREVIEW_PATH'] != null) {
    await tester.runAsync(() async {
      final loader = FontLoader('UiPreview');
      loader.addFont(
        File('C:/Windows/Fonts/msyh.ttc')
            .readAsBytes()
            .then(ByteData.sublistView),
      );
      await loader.load();
      final icons = FontLoader('MaterialIcons');
      icons.addFont(
        File(
          'D:/dev/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
        ).readAsBytes().then(ByteData.sublistView),
      );
      await icons.load();
    });
    theme = theme.copyWith(
      textTheme: theme.textTheme.apply(fontFamily: 'UiPreview'),
    );
  }
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('preview'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => showMaterialsSheet(
                  context,
                  materials: inventory,
                  onSubmit: submit ?? (_) async {},
                ),
                child: const Text('登记耗材'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('登记耗材'));
  await tester.pumpAndSettle();
}

Finder quantity(int id) => find.byKey(ValueKey('material-qty-$id'));
Finder iconButton(String tooltip) => find.byWidgetPredicate(
  (widget) => widget is IconButton && widget.tooltip == tooltip,
);

void main() {
  testWidgets('弹层标题避开摄像头，确认按钮避开底部手势区', (tester) async {
    await openSheet(tester, topInset: 100);
    expect(
      tester.getTopLeft(find.text('登记维保耗材')).dy,
      greaterThanOrEqualTo(100),
    );
    expect(
      tester.getBottomRight(find.byType(FilledButton).last).dy,
      lessThanOrEqualTo(756),
    );
    expect(tester.takeException(), isNull);

    final previewPath = Platform.environment['UI_PREVIEW_PATH'];
    if (previewPath != null) {
      await tester.tap(find.byTooltip('增加LED 灯管'));
      await tester.pumpAndSettle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('preview')),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(previewPath).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
  });

  testWidgets('小屏大字与键盘同时出现时仍可确认登记', (tester) async {
    await openSheet(tester, size: const Size(320, 680), scale: 1.4);
    await tester.enterText(quantity(1), '25');
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    tester.view.padding = const FakeViewPadding(top: 44);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final submit = find.text('确认登记（1 种）');
    expect(tester.getBottomRight(submit).dy, lessThanOrEqualTo(400));
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('登记维保耗材'), findsNothing);
  });

  testWidgets('输入数量、搜索及只看已选后仍保留正确提交值', (tester) async {
    List<Map<String, int>>? payload;
    await openSheet(tester, submit: (items) async => payload = items);
    await tester.enterText(quantity(1), '12');
    await tester.enterText(find.widgetWithText(TextField, '搜索耗材名称'), '水龙头');
    await tester.pumpAndSettle();
    expect(find.text('LED 灯管'), findsNothing);
    await tester.tap(find.byTooltip('增加水龙头'));
    await tester.pump();
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.tap(find.text('只看已选'));
    await tester.pumpAndSettle();
    expect(find.text('LED 灯管'), findsOneWidget);
    expect(find.text('水龙头'), findsOneWidget);
    expect(find.text('密封胶带'), findsNothing);
    await tester.tap(find.text('确认登记（2 种）'));
    await tester.pumpAndSettle();
    expect(payload, [
      {'materialId': 1, 'quantity': 12},
      {'materialId': 2, 'quantity': 1},
    ]);
    expect(find.text('登记维保耗材'), findsNothing);
  });

  testWidgets('提交失败保留弹层与数量，重试成功才关闭', (tester) async {
    var attempts = 0;
    await openSheet(
      tester,
      submit: (items) async {
        attempts++;
        expect(items.single['quantity'], 7);
        if (attempts == 1) throw ApiException('网络连接超时');
      },
    );
    await tester.enterText(quantity(1), '7');
    await tester.pump();
    await tester.tap(find.text('确认登记（1 种）'));
    await tester.pumpAndSettle();
    expect(find.text('登记维保耗材'), findsOneWidget);
    expect(find.textContaining('已保留所选数量'), findsOneWidget);
    expect(tester.widget<TextField>(quantity(1)).controller!.text, '7');
    await tester.tap(find.text('确认登记（1 种）'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('登记维保耗材'), findsNothing);
  });

  testWidgets('请求进行中禁用重复提交、修改和关闭', (tester) async {
    final pending = Completer<void>();
    var attempts = 0;
    await openSheet(
      tester,
      submit: (_) {
        attempts++;
        return pending.future;
      },
    );
    await tester.tap(find.byTooltip('增加LED 灯管'));
    await tester.pump();
    final button = find.widgetWithText(FilledButton, '确认登记（1 种）');
    await tester.tap(button);
    await tester.pump();
    expect(find.text('正在登记…'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '正在登记…'))
          .onPressed,
      isNull,
    );
    expect(tester.widget<TextField>(quantity(1)).enabled, isFalse);
    expect(tester.widget<IconButton>(iconButton('关闭耗材登记')).onPressed, isNull);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('登记维保耗材'), findsOneWidget);
    expect(attempts, 1);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('登记维保耗材'), findsNothing);
  });

  testWidgets('已选耗材返回需确认，继续编辑不清空数量', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byTooltip('增加LED 灯管'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃本次耗材登记？'), findsOneWidget);
    await tester.tap(find.text('继续编辑'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(quantity(1)).controller!.text, '1');
    await tester.tap(find.byTooltip('关闭耗材登记'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃登记'));
    await tester.pumpAndSettle();
    expect(find.text('登记维保耗材'), findsNothing);
  });

  testWidgets('数量范围限制为零到999，删除内容等同未选择', (tester) async {
    await openSheet(tester);
    await tester.enterText(quantity(1), '999');
    await tester.pump();
    expect(tester.widget<IconButton>(iconButton('增加LED 灯管')).onPressed, isNull);
    await tester.enterText(quantity(1), '');
    await tester.pump();
    expect(find.text('已选 0 种耗材'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '请选择耗材和数量'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('空库存和搜索无结果显示明确状态', (tester) async {
    await openSheet(tester, inventory: const []);
    expect(find.text('暂无可登记耗材，请联系管理员添加'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('小屏上长错误提示与键盘不会挤走重试按钮', (tester) async {
    await openSheet(
      tester,
      size: const Size(320, 640),
      scale: 1.4,
      submit: (_) async {
        throw ApiException('连接服务器超时，请检查手机和电脑是否仍然连接同一个无线网络');
      },
    );
    await tester.enterText(quantity(1), '2');
    await tester.pump();
    await tester.tap(find.text('确认登记（1 种）'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    tester.view.padding = const FakeViewPadding(top: 44);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getBottomRight(find.text('确认登记（1 种）')).dy,
      lessThanOrEqualTo(340),
    );
  });
}
