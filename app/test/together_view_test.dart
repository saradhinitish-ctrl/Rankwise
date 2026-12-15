import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/margin/together.dart';
import 'package:rankwise/ui/margin/together_view.dart';
import 'package:rankwise/ui/margin/thread_view.dart';
import 'package:rankwise/ui/theme.dart';

class Pair {
  Pair() {
    final (la, lb) = LoopExtraLink.pair();
    a = Together(link: la, clock: () => now, deviceId: 'a', seed: 'p');
    b = Together(link: lb, clock: () => now, deviceId: 'b', seed: 'p');
  }
  DateTime now = DateTime(2026, 12, 15, 22, 0);
  late final Together a, b;
}

Widget wrap(Widget child, {bool night = false}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, c) => RwScope(night: night, child: c!),
      home: child,
    );

Future<void> big(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('the Desk tab opens the sheet; good night and the daily question work from it', (tester) async {
    await big(tester);
    final p = Pair();
    await tester.pumpWidget(wrap(TogetherLayer(together: p.a, child: const SizedBox.expand())));
    await tester.tap(find.byKey(const ValueKey('desk-tab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('desk-sheet')), findsOneWidget);
    expect(find.text(p.a.todaysQuestion), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('goodnight')));
    await tester.pumpAndSettle();
    expect(p.b.theySaidGoodnight, isTrue);
    expect(find.text('Waiting for theirs…'), findsOneWidget);
    p.b.sayGoodnight();
    await tester.pumpAndSettle();
    expect(find.text('1 night in a row'), findsOneWidget);

    p.b.answer('the long walk');
    await tester.pumpAndSettle();
    expect(find.text('They answered. Write yours to see it.'), findsOneWidget);
    expect(find.textContaining('the long walk'), findsNothing, reason: 'theirs stays closed until I answer');
    await tester.enterText(find.byKey(const ValueKey('answer-field')), 'your laugh');
    await tester.tap(find.byKey(const ValueKey('answer-send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('their-answer')), findsOneWidget);
    expect(find.textContaining('the long walk'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('mood-calm')));
    await tester.pumpAndSettle();
    expect(p.b.theirMood, Mood.calm);

    await tester.enterText(find.byKey(const ValueKey('page-field')), 'Rain all day.');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(p.b.pages[p.b.today]?.theirs?.text, 'Rain all day.');
    p.a.dispose();
    p.b.dispose();
  });

  testWidgets('their focus pulse shows as a focus timer and goes away when it stops', (tester) async {
    await big(tester);
    final p = Pair();
    p.now = DateTime.now();
    await tester.pumpWidget(wrap(TogetherLayer(together: p.a, child: const SizedBox.expand())));
    await tester.runAsync(() => p.b.pulse(66));
    await tester.pump();
    expect(find.text('Focus pace 66'), findsOneWidget);
    await tester.runAsync(() => p.b.pulse(0));
    await tester.pump();
    expect(find.byKey(const ValueKey('their-pulse')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
    p.a.dispose();
    p.b.dispose();
  });

  testWidgets('a place letter stays sealed away from the place and opens there', (tester) async {
    await big(tester);
    final p = Pair();
    var here = (13.0500, 77.6000);
    final line = Line(id: 'x1', mine: false, at: p.now, text: '')..lock = {'pl': 'Home'};
    await tester.pumpWidget(wrap(TogetherScope(
      together: p.a,
      locate: () async => here,
      child: Center(child: PlaceSeal(line: line, child: const Text('the voice note'))),
    )));
    expect(find.text('the voice note'), findsNothing);
    expect(find.text('Voice letter · opens at Home'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('seal-x1')));
    await tester.pumpAndSettle();
    expect(find.text('Mark where Home is in Desk first.'), findsOneWidget);

    p.a.setPlace('Home', 12.9716, 77.5946);
    await tester.tap(find.byKey(const ValueKey('seal-x1')));
    await tester.pumpAndSettle();
    expect(find.text('Not at Home yet.'), findsOneWidget);
    expect(find.text('the voice note'), findsNothing);

    here = (12.9718, 77.5947);
    await tester.tap(find.byKey(const ValueKey('seal-x1')));
    await tester.pumpAndSettle();
    expect(find.text('the voice note'), findsOneWidget);
    expect(p.b.isOpen('x1'), isTrue, reason: 'the sender sees it was opened');
    p.a.dispose();
    p.b.dispose();
  });

  testWidgets('a screenshot notice shows in the timeline', (tester) async {
    await big(tester);
    final (la, lb) = LoopLink.pair();
    final t = Thread(link: la, deviceId: 'a', clock: () => DateTime(2026, 12, 15, 21, 5));
    final other = Thread(link: lb, deviceId: 'b');
    t.addLocalNote({'k': 'ss', 's': 'shot'}, at: DateTime(2026, 12, 15, 21, 5));
    await tester.pumpWidget(wrap(ThreadView(thread: t, name: 'Doubt notes', clock: () => DateTime(2026, 12, 15, 21, 6))));
    await tester.pump();
    expect(find.text('They tried to take a screenshot · 21:05'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
    t.dispose();
    other.dispose();
  });

  testWidgets('the Desk fits a small phone, day and night, with everything filled in', (tester) async {
    for (final night in [false, true]) {
      tester.view.physicalSize = const Size(360, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final p = Pair();
      p.a.answer('a long answer that wraps over a few lines on a small phone screen');
      p.b.answer('and theirs, which is also not short at all');
      p.a.sayGoodnight();
      p.b.sayGoodnight();
      p.b.setMood(Mood.missing);
      p.a.setPlace('Home', 1, 2);
      await tester.pumpWidget(wrap(TogetherSheet(together: p.a), night: night));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('1 night in a row'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      p.a.dispose();
      p.b.dispose();
    }
  });
}
