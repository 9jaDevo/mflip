import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/progression/session_progress.dart';
import 'package:mflip/features/saga_map/saga_map_screen.dart';

void main() {
  const evidence = String.fromEnvironment('MFLIP_MAP_CAPTURE');
  testWidgets(
    'chapter heading and four to ten digit locked labels stay readable',
    (tester) async {
      final levels = LevelConfig.decodeList(
        File('assets/levels/levels_1_to_20.json').readAsStringSync(),
      );
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      if (evidence.isNotEmpty) {
        await tester.runAsync(() async {
          final root = Platform.environment['FLUTTER_ROOT']!;
          final fonts = '$root/bin/cache/artifacts/material_fonts';
          for (final entry in {
            'Roboto': '$fonts/roboto-bold.ttf',
            'MaterialIcons': '$fonts/materialicons-regular.otf',
            'serif': 'C:/Windows/Fonts/georgiab.ttf',
            'Symbols': 'C:/Windows/Fonts/seguisym.ttf',
          }.entries) {
            final font = FontLoader(entry.key)
              ..addFont(
                Future.value(
                  ByteData.sublistView(File(entry.value).readAsBytesSync()),
                ),
              );
            await font.load();
          }
        });
      }
      for (final id in [22, 1001, 10001, 1000001, 1000000001]) {
        tester.view.physicalSize = id == 22
            ? const Size(1728, 1080)
            : const Size(414, 896);
        final progress = SessionProgress()
          ..mergeCampaign(
            highest: id,
            ranked: {},
            unranked: {},
            claims: {},
            achievements: {},
          );
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              key: ValueKey(id),
              theme: ThemeData.dark().copyWith(
                textTheme: ThemeData.dark().textTheme.apply(
                  fontFamily: 'Roboto',
                  fontFamilyFallback: const ['Symbols'],
                ),
              ),
              home: SagaMapScreen(progress: progress, levels: levels),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        final scroll = find.byType(SingleChildScrollView).last;
        if (id == 22) {
          final title = tester.getRect(find.text('Obsidian Foundry'));
          expect(title.top, greaterThanOrEqualTo(tester.getRect(scroll).top));
        }
        final next = id + 1;
        final node = find.byKey(ValueKey('node-$next'));
        final lock = find.descendant(
          of: node,
          matching: find.byIcon(Icons.lock),
        );
        final label = find.byKey(ValueKey('label-$next'));
        expect(tester.widget<Text>(label).data, '$next');
        final box = tester.renderObject<RenderBox>(label);
        final bounds = MatrixUtils.transformRect(
          box.getTransformTo(null),
          Offset.zero & box.size,
        );
        expect(bounds.overlaps(tester.getRect(lock)), isFalse);
        expect(bounds.height, greaterThan(evidence.isEmpty ? 7 : 9));
        expect(tester.takeException(), isNull);
        if (evidence.isNotEmpty) {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            File(
              '$evidence/map-$id.png',
            ).writeAsBytesSync(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
      }
    },
  );
}
