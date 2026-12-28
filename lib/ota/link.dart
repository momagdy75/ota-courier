import 'dart:typed_data';

class LinkLost implements Exception {
  const LinkLost();
}

enum ChunkReply { accepted, badChecksum, wrongOffset }

/// What a device must support to be updated. Implement it with GATT writes and
/// notifications to update real hardware.
abstract interface class UpdateLink {
  /// Bytes already stored for this image. This is what makes resuming possible:
  /// the device, not the phone, is the source of truth.
  Future<int> begin({required int size, required int imageCrc});

  /// Throws [LinkLost] when the connection drops, or never got the reply.
  Future<ChunkReply> write(int offset, Uint8List data, int crc);

  /// Checks the whole image, then switches to the new boot slot.
  Future<bool> commit();
}
