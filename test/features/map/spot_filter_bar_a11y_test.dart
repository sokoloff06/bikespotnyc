import 'dart:math' as math;
import 'dart:ui' show Tristate;

import 'package:bikespotnyc/core/models/spot_filter.dart';
import 'package:bikespotnyc/features/map/widgets/spot_filter_bar.dart';
import 'package:bikespotnyc/main.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

double _relativeLuminance(Color color) {
  double linearize(double channel) {
    return channel <= 0.03928
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  final r = linearize(color.r);
  final g = linearize(color.g);
  final b = linearize(color.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color a, Color b) {
  final lumA = _relativeLuminance(a);
  final lumB = _relativeLuminance(b);
  final lighter = math.max(lumA, lumB);
  final darker = math.min(lumA, lumB);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('SpotFilterBar behavior & semantics', () {
    testWidgets(
      'renders all 3 filter pills, fires onFilterSelected only on change, and updates selected semantics',
      (WidgetTester tester) async {
        final semanticsHandle = tester.ensureSemantics();
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          var currentFilter = SpotFilter.all;
          final selectedEvents = <SpotFilter>[];

          await tester.pumpWidget(
            MaterialApp(
              theme: MyApp.buildMaterialTheme(Brightness.light),
              home: Scaffold(
                body: StatefulBuilder(
                  builder: (context, setState) {
                    return SpotFilterBar(
                      selectedFilter: currentFilter,
                      onFilterSelected: (next) {
                        selectedEvents.add(next);
                        setState(() {
                          currentFilter = next;
                        });
                      },
                    );
                  },
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('All'), findsOneWidget);
          expect(find.text('Bike Corrals'), findsOneWidget);
          expect(find.text('Sidewalk Racks'), findsOneWidget);

          expect(
            find.bySemanticsLabel('All bike parking spots'),
            findsOneWidget,
          );
          expect(find.bySemanticsLabel('Bike Corrals only'), findsOneWidget);
          expect(find.bySemanticsLabel('Sidewalk Racks only'), findsOneWidget);

          expect(
            tester
                .getSemantics(find.bySemanticsLabel('All bike parking spots'))
                .flagsCollection
                .isSelected,
            Tristate.isTrue,
          );
          expect(
            tester
                .getSemantics(find.bySemanticsLabel('Bike Corrals only'))
                .flagsCollection
                .isSelected,
            Tristate.isFalse,
          );
          expect(
            tester
                .getSemantics(find.bySemanticsLabel('Sidewalk Racks only'))
                .flagsCollection
                .isSelected,
            Tristate.isFalse,
          );

          // Tapping the already-selected pill is a no-op.
          await tester.tap(find.text('All'));
          await tester.pumpAndSettle();
          expect(selectedEvents, isEmpty);

          // Switching to Bike Corrals fires callback once and updates selected state.
          await tester.tap(find.text('Bike Corrals'));
          await tester.pumpAndSettle();
          expect(selectedEvents, <SpotFilter>[SpotFilter.corralsOnly]);
          expect(
            tester
                .getSemantics(find.bySemanticsLabel('All bike parking spots'))
                .flagsCollection
                .isSelected,
            Tristate.isFalse,
          );
          expect(
            tester
                .getSemantics(find.bySemanticsLabel('Bike Corrals only'))
                .flagsCollection
                .isSelected,
            Tristate.isTrue,
          );

          // Re-tapping Bike Corrals is a no-op.
          await tester.tap(find.text('Bike Corrals'));
          await tester.pumpAndSettle();
          expect(selectedEvents, <SpotFilter>[SpotFilter.corralsOnly]);

          // Switching to Sidewalk Racks fires callback once and updates selected state.
          await tester.tap(find.text('Sidewalk Racks'));
          await tester.pumpAndSettle();
          expect(selectedEvents, <SpotFilter>[
            SpotFilter.corralsOnly,
            SpotFilter.sidewalkRacksOnly,
          ]);
          expect(
            tester
                .getSemantics(find.bySemanticsLabel('Sidewalk Racks only'))
                .flagsCollection
                .isSelected,
            Tristate.isTrue,
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'respects SafeArea top inset when mounted in top Stack position',
      (WidgetTester tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          await tester.pumpWidget(
            CupertinoApp(
              theme: MyApp.buildCupertinoTheme(Brightness.light),
              home: MediaQuery(
                data: const MediaQueryData(padding: EdgeInsets.only(top: 59)),
                child: CupertinoPageScaffold(
                  child: Stack(
                    children: [
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: SafeArea(
                          bottom: false,
                          child: SpotFilterBar(
                            selectedFilter: SpotFilter.all,
                            onFilterSelected: (_) {},
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final barTopLeft = tester.getTopLeft(find.byType(SpotFilterBar));
          expect(barTopLeft.dy, greaterThanOrEqualTo(59.0));
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  });

  group('SpotFilterBar accessibility', () {
    test(
      'pill palette meets WCAG AA >= 4.5:1 contrast in all selected and unselected states',
      () {
        expect(
          _contrastRatio(SpotFilterBar.selectedPrimaryColor, Colors.white),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(SpotFilterBar.selectedCorralColor, Colors.white),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(
            SpotFilterBar.lightSurfaceColor,
            SpotFilterBar.lightForegroundColor,
          ),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(
            SpotFilterBar.darkSurfaceColor,
            SpotFilterBar.darkForegroundColor,
          ),
          greaterThanOrEqualTo(4.5),
        );
      },
    );

    testWidgets(
      'meets Android tap target, labeled target, and text contrast guidelines in light and dark themes',
      (WidgetTester tester) async {
        final semanticsHandle = tester.ensureSemantics();
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          for (final brightness in <Brightness>[
            Brightness.light,
            Brightness.dark,
          ]) {
            for (final selected in SpotFilter.values) {
              await tester.pumpWidget(
                MaterialApp(
                  theme: MyApp.buildMaterialTheme(brightness),
                  home: Scaffold(
                    body: SpotFilterBar(
                      selectedFilter: selected,
                      onFilterSelected: (_) {},
                    ),
                  ),
                ),
              );
              await tester.pumpAndSettle();

              for (final filter in SpotFilter.values) {
                final finder = find.bySemanticsLabel(filter.semanticsLabel);
                final node = tester.getSemantics(finder);
                expect(node.flagsCollection.isButton, isTrue);
                expect(
                  node.flagsCollection.isSelected,
                  filter == selected ? Tristate.isTrue : Tristate.isFalse,
                );
                expect(
                  node.getSemanticsData().hasAction(SemanticsAction.tap),
                  isTrue,
                );
                expect(node.rect.width, greaterThanOrEqualTo(48.0));
                expect(node.rect.height, greaterThanOrEqualTo(48.0));

                final pillMaterial = tester.widget<Material>(
                  find
                      .descendant(of: finder, matching: find.byType(Material))
                      .first,
                );
                final labelText = tester.widget<Text>(find.text(filter.label));
                expect(
                  _contrastRatio(pillMaterial.color!, labelText.style!.color!),
                  greaterThanOrEqualTo(4.5),
                );
              }

              await expectLater(
                tester,
                meetsGuideline(androidTapTargetGuideline),
              );
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );
              await expectLater(tester, meetsGuideline(textContrastGuideline));
            }
          }
        } finally {
          debugDefaultTargetPlatformOverride = null;
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'meets iOS tap target, labeled target, and text contrast guidelines in light and dark themes',
      (WidgetTester tester) async {
        final semanticsHandle = tester.ensureSemantics();
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          for (final brightness in <Brightness>[
            Brightness.light,
            Brightness.dark,
          ]) {
            for (final selected in SpotFilter.values) {
              await tester.pumpWidget(
                CupertinoApp(
                  theme: MyApp.buildCupertinoTheme(brightness),
                  home: CupertinoPageScaffold(
                    child: SpotFilterBar(
                      selectedFilter: selected,
                      onFilterSelected: (_) {},
                    ),
                  ),
                ),
              );
              await tester.pumpAndSettle();

              for (final filter in SpotFilter.values) {
                final finder = find.bySemanticsLabel(filter.semanticsLabel);
                final node = tester.getSemantics(finder);
                expect(node.flagsCollection.isButton, isTrue);
                expect(
                  node.flagsCollection.isSelected,
                  filter == selected ? Tristate.isTrue : Tristate.isFalse,
                );
                expect(
                  node.getSemanticsData().hasAction(SemanticsAction.tap),
                  isTrue,
                );
                expect(node.rect.width, greaterThanOrEqualTo(44.0));
                expect(node.rect.height, greaterThanOrEqualTo(44.0));

                final pillBox = tester.widget<DecoratedBox>(
                  find
                      .descendant(
                        of: finder,
                        matching: find.byType(DecoratedBox),
                      )
                      .first,
                );
                final decoration = pillBox.decoration as BoxDecoration;
                final labelText = tester.widget<Text>(find.text(filter.label));
                expect(
                  _contrastRatio(decoration.color!, labelText.style!.color!),
                  greaterThanOrEqualTo(4.5),
                );
              }

              await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );
              await expectLater(tester, meetsGuideline(textContrastGuideline));
            }
          }
        } finally {
          debugDefaultTargetPlatformOverride = null;
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'renders without overflow at 2.0x text scaling on 320x480 Android viewport',
      (WidgetTester tester) async {
        final semanticsHandle = tester.ensureSemantics();
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        tester.view.physicalSize = const Size(320, 480);
        tester.view.devicePixelRatio = 1.0;
        try {
          SpotFilter? tappedFilter;
          await tester.pumpWidget(
            MaterialApp(
              theme: MyApp.buildMaterialTheme(Brightness.light),
              builder: (context, child) {
                final data = MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2.0));
                return MediaQuery(data: data, child: child!);
              },
              home: Scaffold(
                body: SpotFilterBar(
                  selectedFilter: SpotFilter.all,
                  onFilterSelected: (filter) => tappedFilter = filter,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('All'), findsOneWidget);
          expect(find.text('Bike Corrals'), findsOneWidget);
          expect(find.text('Sidewalk Racks'), findsOneWidget);

          await tester.ensureVisible(find.text('Sidewalk Racks'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Sidewalk Racks'));
          await tester.pumpAndSettle();
          expect(tappedFilter, SpotFilter.sidewalkRacksOnly);

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        } finally {
          tester.view.reset();
          debugDefaultTargetPlatformOverride = null;
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'renders without overflow at 2.0x text scaling on 320x480 iOS viewport',
      (WidgetTester tester) async {
        final semanticsHandle = tester.ensureSemantics();
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        tester.view.physicalSize = const Size(320, 480);
        tester.view.devicePixelRatio = 1.0;
        try {
          SpotFilter? tappedFilter;
          await tester.pumpWidget(
            CupertinoApp(
              theme: MyApp.buildCupertinoTheme(Brightness.dark),
              builder: (context, child) {
                final data = MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2.0));
                return MediaQuery(data: data, child: child!);
              },
              home: CupertinoPageScaffold(
                child: SpotFilterBar(
                  selectedFilter: SpotFilter.corralsOnly,
                  onFilterSelected: (filter) => tappedFilter = filter,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('All'), findsOneWidget);
          expect(find.text('Bike Corrals'), findsOneWidget);
          expect(find.text('Sidewalk Racks'), findsOneWidget);

          await tester.ensureVisible(find.text('Sidewalk Racks'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Sidewalk Racks'));
          await tester.pumpAndSettle();
          expect(tappedFilter, SpotFilter.sidewalkRacksOnly);

          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        } finally {
          tester.view.reset();
          debugDefaultTargetPlatformOverride = null;
          semanticsHandle.dispose();
        }
      },
    );
  });
}
