import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/widgets/coach_marks.dart';
import 'package:seldon/widgets/pen_doodle.dart';

const _color = Color(0xFFFF7E65);

class Tour {
  final top = GlobalKey();
  final bottom = GlobalKey();
  final unmounted = GlobalKey();
  final bottomInset = ValueNotifier<double>(0);
  int done = 0;

  CoachStep step(GlobalKey target, String title, {bool circle = false}) =>
      CoachStep(target, title, '$title text', _color, circle: circle);

  Future<void> pump(WidgetTester tester, List<CoachStep> steps) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: ColoredBox(
          color: const Color(0xFFFFFFFF),
          child: Stack(
            children: [
              ValueListenableBuilder(
                valueListenable: bottomInset,
                builder: (context, inset, _) => Padding(
                  padding: EdgeInsets.only(bottom: inset),
                  child: Column(
                    children: [
                      SizedBox(key: top, height: 80, width: double.infinity),
                      const Spacer(),
                      SizedBox(key: bottom, height: 64, width: 120),
                    ],
                  ),
                ),
              ),
              Positioned.fill(
                child: CoachMarks(steps: steps, onDone: () => done++),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('advances by tapping anywhere', (tester) async {
    final tour = Tour();
    await tour.pump(tester, [
      tour.step(tour.bottom, 'one'),
      tour.step(tour.top, 'two'),
      tour.step(tour.bottom, 'three', circle: true),
    ]);
    expect(find.text('one'), findsOneWidget);
    expect(find.text('Tippen, um weiterzumachen'), findsOneWidget);

    await tester.tapAt(const Offset(5, 300));
    await tester.pumpAndSettle();
    expect(find.text('two'), findsOneWidget);

    await tester.tapAt(const Offset(5, 300));
    await tester.pumpAndSettle();
    expect(find.text('three'), findsOneWidget);
    expect(find.text('Tippen, um loszulegen'), findsOneWidget);
    expect(find.text('Überspringen'), findsNothing);

    await tester.tapAt(const Offset(5, 300));
    await tester.pumpAndSettle();
    expect(tour.done, 1);
  });

  testWidgets('swiping down finishes the last step only', (tester) async {
    final tour = Tour();
    await tour.pump(tester, [
      tour.step(tour.bottom, 'one'),
      tour.step(tour.top, 'two'),
    ]);

    await tester.dragFrom(const Offset(200, 200), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(tour.done, 0);
    expect(find.text('one'), findsOneWidget);

    await tester.tapAt(const Offset(5, 300));
    await tester.pumpAndSettle();
    expect(find.text('two'), findsOneWidget);

    await tester.dragFrom(const Offset(200, 200), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(tour.done, 0);

    await tester.dragFrom(const Offset(200, 200), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(tour.done, 1);
  });

  testWidgets('each step is announced once when it appears', (tester) async {
    final tour = Tour();
    final shown = <String>[];
    CoachStep announced(GlobalKey target, String title) => CoachStep(
      target,
      title,
      '$title text',
      _color,
      onShow: () => shown.add(title),
    );
    await tour.pump(tester, [
      announced(tour.bottom, 'one'),
      announced(tour.top, 'two'),
    ]);
    expect(shown, ['one']);

    await tester.tapAt(const Offset(5, 300));
    await tester.pumpAndSettle();
    expect(shown, ['one', 'two']);
  });

  testWidgets('skipping finishes once', (tester) async {
    final tour = Tour();
    await tour.pump(tester, [
      tour.step(tour.bottom, 'one'),
      tour.step(tour.top, 'two'),
    ]);
    await tester.tap(find.text('Überspringen'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 300));
    await tester.pumpAndSettle();
    expect(tour.done, 1);
  });

  testWidgets('back skips', (tester) async {
    final tour = Tour();
    await tour.pump(tester, [tour.step(tour.bottom, 'one')]);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tour.done, 1);
  });

  testWidgets('follows a target that moves while shown', (tester) async {
    final tour = Tour();
    await tour.pump(tester, [tour.step(tour.bottom, 'one')]);
    Rect drawnAround() =>
        (tester
                    .widget<CustomPaint>(
                      find.byWidgetPredicate(
                        (widget) =>
                            widget is CustomPaint &&
                            widget.painter is PenDoodle,
                      ),
                    )
                    .painter!
                as PenDoodle)
            .target;

    tour.bottomInset.value = 48;
    await tester.pumpAndSettle();

    expect(drawnAround(), tester.getRect(find.byKey(tour.bottom)));
  });

  testWidgets('steps without a laid-out target are left out', (tester) async {
    final tour = Tour();
    await tour.pump(tester, [
      tour.step(tour.unmounted, 'hidden'),
      tour.step(tour.top, 'shown'),
      tour.step(tour.unmounted, 'hidden too'),
    ]);
    expect(find.text('hidden'), findsNothing);
    expect(find.text('shown'), findsOneWidget);

    await tester.tapAt(const Offset(5, 300));
    await tester.pumpAndSettle();
    expect(tour.done, 1);
  });

  for (final size in [const Size(393, 760), const Size(800, 360)]) {
    testWidgets('fits at ${size.width}x${size.height}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final tour = Tour();
      await tour.pump(tester, [
        CoachStep(tour.bottom, 'Körbe', 'A basket is a list. ' * 4, _color),
        CoachStep(tour.top, 'Settings', 'Swipe down. ' * 6, _color),
      ]);
      expect(tester.takeException(), isNull);
      await tester.tapAt(const Offset(5, 200));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
