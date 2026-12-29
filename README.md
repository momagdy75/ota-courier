# OTA Courier

Sends firmware to a device over a bad Bluetooth link and always finishes with the exact image, or leaves the old firmware alone. Built with Flutter.

**[Try the live demo](https://momagdy75.github.io/ota-courier/)** in your browser. Nothing to install.

<img src="docs/update.png" width="300" alt="OTA Courier part way through an update after several reconnects">

The device is simulated. Move the sliders during an update to add radio noise and disconnects.

## How it stays reliable

| Problem | What the courier does |
| --- | --- |
| A chunk arrives corrupted | Its CRC-32 fails, so it is sent again at half the size |
| The link improves | Eight good chunks in a row double the size again |
| The connection drops | It waits, longer each time, then reconnects |
| The data arrived but the reply was lost | It asks the device how much it has, so nothing is written twice |
| The user pauses | The next start continues from the same byte |
| A different image is sent | Old partial data is discarded, never mixed |
| The final checksum is wrong | The device keeps its current firmware |

The main test sends an image through 25 different patterns of noise and disconnects, then checks that the installed image is identical and that no byte was stored twice.

## Structure

```
lib/ota      transfer logic and checksums, plain Dart
lib/device   the simulated device
lib/ui       one screen
```

To update real hardware, implement [`UpdateLink`](lib/ota/link.dart): begin, write and commit.

## Run it

```bash
flutter pub get
flutter run
flutter test
```

## Limits

Images are checked for damage, not for origin. A product should also verify a signature on the device before booting.

MIT licensed. The Sora font is under the SIL Open Font License.
