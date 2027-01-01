import 'package:flutter_test/flutter_test.dart';

import 'host.dart';

void main() {
  testWidgets('a tap switches off and on by the rules', (tester) async {
    final scene = await Scene.open(tester);
    await scene.until(() => scene.reads('Ready'));
    expect(scene.shows('lit'), isTrue);
    expect(scene.shows('panel: Ready for builds'), isTrue);

    await scene.tap();
    await scene.until(() => scene.reads('Off'));
    expect(scene.shows('unlit'), isTrue);
    expect(find.textContaining('warning: '), findsNothing);
    expect(scene.here.state['set'], 'off');

    await scene.tap();
    await scene.until(() => scene.reads('Ready'));
    expect(scene.here.asked, [
      ['accept', 'off'],
      ['accept', 'auto'],
    ]);
    await scene.close();
  });

  testWidgets('a change from outside shows without a tap', (tester) async {
    final scene = await Scene.open(tester);
    await scene.until(() => scene.reads('Ready'));

    await tester.runAsync(() => scene.here.fromQueuePage(['accept', 'off']));
    await scene.until(() => scene.reads('Off'));

    // The legacy Queue page can also send an explicit on.
    await tester.runAsync(() => scene.here.fromQueuePage(['accept', 'on']));
    await scene.until(() => scene.reads('Ready'));
    expect(scene.shows('lit'), isTrue);
    await scene.tap();
    await scene.until(() => scene.reads('Off'));

    await tester.runAsync(
      () => scene.here.fromQueuePage(['switch', 'set', 'cores', '2']),
    );
    await scene.until(() => scene.shows('Cores for builds: 2'));
    expect(scene.here.asked, [
      ['accept', 'off'],
    ]);
    await scene.close();
  });

  testWidgets('a wait says for what, also for a reason it does not know', (
    tester,
  ) async {
    final scene = await Scene.open(tester, {
      'accepts': false,
      'reason': 'on-battery',
    });
    await scene.until(() => scene.reads('On, waits for external power'));
    expect(scene.shows('lit'), isTrue);
    expect(scene.shows('warning: Takes no builds now'), isTrue);

    scene.here.change({
      'reason': 'moon-is-full',
      'text': 'asama takes no builds now: the moon is full',
    });
    await scene.until(() => scene.reads('On, the moon is full'));

    scene.here.change({'accepts': true, 'reason': '', 'text': ''});
    await scene.until(() => scene.reads('Ready'));
    expect(find.textContaining('warning: '), findsNothing);
    await scene.close();
  });

  testWidgets('a refused tap leaves the switch and says why', (tester) async {
    final scene = await Scene.open(tester);
    await scene.until(() => scene.reads('Ready'));
    scene.here.refuse('the disk is read-only\n');

    await scene.tap();
    await scene.until(() => scene.reads('Not changed'));
    expect(scene.shows('lit'), isTrue);
    expect(
      find.textContaining('The launcher refused: the disk is read-only.'),
      findsOneWidget,
    );

    // The next word of the launcher takes the place of the old problem.
    scene.here.change({'running': 1});
    await scene.until(() => scene.reads('Building'));
    await scene.close();
  });

  testWidgets('a launcher that goes away comes back by itself', (tester) async {
    final scene = await Scene.open(tester);
    await scene.until(() => scene.reads('Ready'));

    scene.here.stop();
    await scene.until(() => scene.reads('Unavailable'));
    expect(scene.shows('unlit'), isTrue);
    expect(scene.shows('panel: The build launcher is not running'), isTrue);
    expect(find.textContaining('Cores for builds'), findsNothing);
    final answer = await scene.press('cores', '2');
    expect(answer.message, 'The build launcher is not running.');

    scene.here
      ..change({'running': 2})
      ..startAgain();
    await scene.until(() => scene.reads('Building 2'));
    expect(scene.here.asked, isEmpty);
    await scene.close();
  });

  testWidgets('without the program it is unavailable, and a tap asks again', (
    tester,
  ) async {
    final scene = await Scene.open(tester, const {}, false);
    await scene.until(() => scene.reads('Unavailable'));
    scene.here.install();
    await scene.tap();
    await scene.until(() => scene.reads('Ready'));
    // It asked for the launcher, not for a change of the switch.
    expect(scene.here.asked, isEmpty);
    await scene.close();
  });

  testWidgets('before the heat test a tap does nothing', (tester) async {
    final scene = await Scene.open(tester, {
      'tested': false,
      'accepts': false,
      'reason': 'not-tested',
    });
    await scene.until(() => scene.reads('Needs its heat test'));
    expect(scene.shows('unlit'), isTrue);
    expect(find.textContaining('warning: '), findsNothing);
    await scene.tap();
    await tester.pump();
    expect(scene.pending, isFalse);
    expect(scene.here.asked, isEmpty);

    // The rules can be set already.
    expect((await scene.press('cores', '2')).message, '');
    expect(scene.here.options['cores'], 2);

    scene.here.change({'tested': true, 'accepts': true, 'reason': ''});
    await scene.until(() => scene.reads('Ready'));
    await scene.close();
  });
}
