import 'dart:async';

import 'package:caffeine/src/caffeine_controller.dart';
import 'package:caffeine/src/options.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'private_bus.dart';
import 'shell_fakes.dart';

void main() {
  late PrivateBus bus;
  late RecordingScreenSaver screenSaver;

  // Torn down in reverse: the shell, the service, then the bus.
  Future<void> serve(RecordingScreenSaver service) async {
    screenSaver = service;
    final client = await service.serve(bus);
    addTearDown(client.close);
  }

  setUp(() async {
    bus = await PrivateBus.start();
    addTearDown(bus.close);
  });

  ProviderContainer shell({Map<String, Object> options = const {}}) {
    final container = ProviderContainer(
      overrides: shellOverrides(bus, options: options),
    );
    addTearDown(container.dispose);
    return container;
  }

  group('the offWithScreen option', () {
    test('is on until the user sets it', () {
      expect(offWithScreen.read(const ShellSettings()), isTrue);
    });

    test('reads what Settings saved under caffeine.offWithScreen', () {
      ShellSettings saved(Object value) => ShellSettings(
        plugins: ShellPluginSettings(values: {'caffeine.offWithScreen': value}),
      );
      expect(offWithScreen.id, 'caffeine.offWithScreen');
      expect(offWithScreen.read(saved(false)), isFalse);
      expect(offWithScreen.read(saved(true)), isTrue);
      // A value of the wrong type counts as unset.
      expect(offWithScreen.read(saved('no')), isTrue);
    });
  });

  test('with the option on, the screen going off turns Caffeine off', () async {
    await serve(RecordingScreenSaver());
    final container = shell();
    await container.read(caffeineProvider.notifier).toggle();
    expect(container.read(caffeineProvider), isA<CaffeineOn>());

    container.read(fakeLockProvider.notifier).lock();

    await eventually(() => container.read(caffeineProvider) is CaffeineOff);
    expect(screenSaver.held, isEmpty);
    expect(screenSaver.calls.last, 'UnInhibit(1)');
  });

  test('with the option off, Caffeine stays on', () async {
    await serve(RecordingScreenSaver());
    final container = shell(options: {'caffeine.offWithScreen': false});
    await container.read(caffeineProvider.notifier).toggle();

    container.read(fakeLockProvider.notifier).lock();
    await pumpEventQueue();

    expect(container.read(caffeineProvider), isA<CaffeineOn>());
    expect(screenSaver.held, hasLength(1));
    expect(screenSaver.calls, hasLength(1));
  });

  test('the option is read when the screen goes off', () async {
    await serve(RecordingScreenSaver());
    final container = shell(options: {'caffeine.offWithScreen': false});
    await container.read(caffeineProvider.notifier).toggle();
    container
        .read(shellSettingsProvider.notifier)
        .setPluginOption('caffeine.offWithScreen', true);

    container.read(fakeLockProvider.notifier).lock();

    await eventually(() => container.read(caffeineProvider) is CaffeineOff);
    expect(screenSaver.held, isEmpty);
  });

  test('a screen-off while turning on ends off', () async {
    final answer = Completer<void>();
    await serve(RecordingScreenSaver(inhibitAnswer: answer.future));
    final container = shell();
    final turningOn = container.read(caffeineProvider.notifier).toggle();

    container.read(fakeLockProvider.notifier).lock();
    await pumpEventQueue();
    expect(container.read(caffeineProvider), isA<CaffeineStarting>());
    answer.complete();
    await turningOn;

    expect(container.read(caffeineProvider), isA<CaffeineOff>());
    expect(screenSaver.calls, [
      'Inhibit(Caffeine, Keep the screen on)',
      'UnInhibit(1)',
    ]);
    expect(screenSaver.held, isEmpty);
  });

  test('only the change to locked counts', () async {
    await serve(RecordingScreenSaver());
    // Nothing listens to caffeineProvider here, as when the shade is closed.
    final container = shell();
    final lock = container.read(fakeLockProvider.notifier);
    final caffeine = container.read(caffeineProvider.notifier);

    // Turned on while locked: Caffeine stays on until the next screen-off.
    lock.lock();
    await pumpEventQueue();
    await caffeine.toggle();
    await pumpEventQueue();
    expect(container.read(caffeineProvider), isA<CaffeineOn>());

    // The next screen-off turns it off; unlocking does not turn it on.
    lock.unlock();
    await pumpEventQueue();
    lock.lock();
    await eventually(() => container.read(caffeineProvider) is CaffeineOff);
    lock.unlock();
    await pumpEventQueue();
    expect(container.read(caffeineProvider), isA<CaffeineOff>());
    expect(screenSaver.held, isEmpty);
  });
}
