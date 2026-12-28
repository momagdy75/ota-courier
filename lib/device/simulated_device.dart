import 'dart:math';
import 'dart:typed_data';

import '../ota/crc32.dart';
import '../ota/link.dart';

/// A device with two firmware slots behind an unreliable radio.
class SimulatedDevice implements UpdateLink {
  SimulatedDevice({this.noise = 0.05, this.dropRate = 0.01, this.latency, int seed = 3})
      : _random = Random(seed);

  /// Chance of corruption for a 256-byte chunk. Larger chunks suffer more.
  double noise;

  /// Chance that a write ends in a disconnect.
  double dropRate;
  Duration? latency;

  final Random _random;
  final BytesBuilder _staged = BytesBuilder();
  int _expectedSize = 0;
  int? _expectedCrc;
  int bytesWritten = 0;
  Uint8List? installed;

  @override
  Future<int> begin({required int size, required int imageCrc}) async {
    await _wait();
    if (_expectedCrc != imageCrc || _expectedSize != size) {
      _staged.clear();
      _expectedCrc = imageCrc;
      _expectedSize = size;
    }
    return _staged.length;
  }

  @override
  Future<ChunkReply> write(int offset, Uint8List data, int crc) async {
    await _wait();
    final dropped = _random.nextDouble() < dropRate;
    // Half of all drops lose the data, the other half lose only the reply.
    if (dropped && _random.nextBool()) throw const LinkLost();

    final received = Uint8List.fromList(data);
    if (_random.nextDouble() < noise * data.length / 256) {
      received[_random.nextInt(received.length)] ^= 0x01;
    }
    if (offset != _staged.length) return ChunkReply.wrongOffset;
    if (crc32(received) != crc) return ChunkReply.badChecksum;
    _staged.add(received);
    bytesWritten += received.length;
    if (dropped) throw const LinkLost();
    return ChunkReply.accepted;
  }

  @override
  Future<bool> commit() async {
    await _wait();
    final image = _staged.toBytes();
    if (image.length != _expectedSize || crc32(image) != _expectedCrc) {
      _staged.clear();
      return false;
    }
    installed = image;
    _staged.clear();
    _expectedCrc = null;
    return true;
  }

  Future<void> _wait() async {
    final wait = latency;
    if (wait != null) await Future<void>.delayed(wait);
  }
}
