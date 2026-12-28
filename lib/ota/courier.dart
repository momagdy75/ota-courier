import 'dart:math';
import 'dart:typed_data';

import 'crc32.dart';
import 'link.dart';

enum UpdatePhase { idle, connecting, sending, reconnecting, verifying, done, failed }

class UpdateProgress {
  const UpdateProgress({
    this.phase = UpdatePhase.idle,
    this.sent = 0,
    this.total = 0,
    this.retries = 0,
    this.reconnects = 0,
    this.chunkSize = 0,
    this.error,
  });

  final UpdatePhase phase;
  final int sent;
  final int total;
  final int retries;
  final int reconnects;
  final int chunkSize;
  final String? error;

  double get fraction => total == 0 ? 0 : sent / total;
  bool get running => switch (phase) {
        UpdatePhase.idle || UpdatePhase.done || UpdatePhase.failed => false,
        _ => true,
      };
}

typedef Sleep = Future<void> Function(Duration duration);

/// Sends a firmware image over a link that corrupts data and disconnects.
///
/// * A chunk with a bad checksum is sent again, and the chunk size is halved.
/// * A run of good chunks grows the size again.
/// * After a disconnect it backs off, reconnects and asks the device where to
///   continue, so a lost acknowledgement never writes a chunk twice.
class FirmwareCourier {
  FirmwareCourier(
    this._link, {
    this.minChunk = 32,
    this.maxChunk = 512,
    this.maxReconnects = 12,
    this.maxRetriesPerChunk = 10,
    Sleep? sleep,
  }) : _sleep = sleep ?? Future<void>.delayed;

  final UpdateLink _link;
  final int minChunk;
  final int maxChunk;

  /// Reconnects allowed in a row without any progress.
  final int maxReconnects;
  final int maxRetriesPerChunk;
  final Sleep _sleep;

  bool _cancelled = false;
  void cancel() => _cancelled = true;

  Stream<UpdateProgress> send(Uint8List image) async* {
    _cancelled = false;
    final imageCrc = crc32(image);
    var chunk = maxChunk;
    var offset = 0;
    var retries = 0;
    var reconnects = 0;
    var stalledReconnects = 0;
    var badInARow = 0;
    var goodInARow = 0;
    var connected = false;

    UpdateProgress at(UpdatePhase phase, [String? error]) => UpdateProgress(
          phase: phase,
          sent: offset,
          total: image.length,
          retries: retries,
          reconnects: reconnects,
          chunkSize: chunk,
          error: error,
        );

    yield at(UpdatePhase.connecting);
    while (true) {
      if (_cancelled) {
        yield at(UpdatePhase.failed, 'Update paused. Start again to continue from here.');
        return;
      }
      try {
        if (!connected) {
          offset = await _link.begin(size: image.length, imageCrc: imageCrc);
          connected = true;
          yield at(UpdatePhase.sending);
        }
        if (offset >= image.length) {
          yield at(UpdatePhase.verifying);
          final ok = await _link.commit();
          yield ok
              ? at(UpdatePhase.done)
              : at(UpdatePhase.failed,
                  'The device rejected the image. Its old firmware is safe.');
          return;
        }
        final data =
            Uint8List.sublistView(image, offset, min(offset + chunk, image.length));
        switch (await _link.write(offset, data, crc32(data))) {
          case ChunkReply.accepted:
            offset += data.length;
            stalledReconnects = 0;
            badInARow = 0;
            if (++goodInARow >= 8) {
              chunk = min(chunk * 2, maxChunk);
              goodInARow = 0;
            }
          case ChunkReply.badChecksum:
            retries++;
            goodInARow = 0;
            chunk = max(chunk ~/ 2, minChunk);
            if (++badInARow > maxRetriesPerChunk) {
              yield at(UpdatePhase.failed,
                  'The link is too noisy. Move closer and try again.');
              return;
            }
          case ChunkReply.wrongOffset:
            connected = false;
        }
        yield at(UpdatePhase.sending);
      } on LinkLost {
        connected = false;
        reconnects++;
        if (++stalledReconnects > maxReconnects) {
          yield at(
              UpdatePhase.failed, 'The device is out of reach. Start again to continue.');
          return;
        }
        yield at(UpdatePhase.reconnecting);
        await _sleep(Duration(milliseconds: 150 * (1 << min(stalledReconnects - 1, 5))));
      }
    }
  }
}
