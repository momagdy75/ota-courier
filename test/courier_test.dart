import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ota_courier/device/simulated_device.dart';
import 'package:ota_courier/ota/courier.dart';
import 'package:ota_courier/ota/crc32.dart';

Uint8List image([int size = 20000]) {
  final random = Random(size);
  return Uint8List.fromList(List.generate(size, (_) => random.nextInt(256)));
}

FirmwareCourier courier(SimulatedDevice device) =>
    FirmwareCourier(device, sleep: (_) async {});

void main() {
  test('crc32 matches the published check value', () {
    expect(crc32('123456789'.codeUnits), 0xCBF43926);
  });

  test('a clean link delivers the exact image', () async {
    final device = SimulatedDevice(noise: 0, dropRate: 0);
    final last = await courier(device).send(image()).last;
    expect(last.phase, UpdatePhase.done);
    expect(last.retries, 0);
    expect(device.installed, image());
  });

  test('survives noise and disconnects without writing a byte twice', () async {
    for (var seed = 0; seed < 25; seed++) {
      final device = SimulatedDevice(noise: 0.3, dropRate: 0.1, seed: seed);
      final last = await courier(device).send(image()).last;
      expect(last.phase, UpdatePhase.done, reason: 'seed $seed');
      expect(device.installed, image(), reason: 'seed $seed');
      expect(device.bytesWritten, 20000, reason: 'seed $seed');
    }
  });

  test('noise shrinks chunks', () async {
    final device = SimulatedDevice(noise: 0.4, dropRate: 0);
    final sizes = await courier(device).send(image()).map((p) => p.chunkSize).toSet();
    expect(sizes.reduce(min), lessThan(512));
  });

  test('a paused update continues where it stopped', () async {
    final device = SimulatedDevice(noise: 0, dropRate: 0);
    final first = courier(device);
    await for (final p in first.send(image())) {
      if (p.sent > 8000) first.cancel();
    }
    expect(device.installed, isNull);
    final resumed = await courier(device)
        .send(image())
        .firstWhere((p) => p.phase == UpdatePhase.sending);
    expect(resumed.sent, greaterThan(8000));
  });

  test('a different image never resumes from old data', () async {
    final device = SimulatedDevice(noise: 0, dropRate: 0);
    final first = courier(device);
    await for (final p in first.send(image())) {
      if (p.sent > 8000) first.cancel();
    }
    final other = image(12000);
    await courier(device).send(other).last;
    expect(device.installed, other);
  });

  test('gives up when the device never comes back', () async {
    final last = await courier(SimulatedDevice(dropRate: 1)).send(image()).last;
    expect(last.phase, UpdatePhase.failed);
    expect(last.reconnects, 13);
  });
}
