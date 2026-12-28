import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../device/simulated_device.dart';
import '../ota/courier.dart';

const cream = Color(0xFFFFFBF2);
const coal = Color(0xFF22201C);
const orange = Color(0xFFE8551F);
const teal = Color(0xFF0E7C7B);

class UpdateScreen extends StatefulWidget {
  const UpdateScreen({super.key});

  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
  static final _image = Uint8List.fromList(
    List.generate(160 * 1024, (i) => (i * 31 + (i >> 7)) & 0xFF),
  );

  final _device = SimulatedDevice(latency: const Duration(milliseconds: 12));
  late final _courier = FirmwareCourier(_device);
  StreamSubscription<UpdateProgress>? _run;
  UpdateProgress _progress = const UpdateProgress();
  final List<String> _log = [];

  @override
  void dispose() {
    _run?.cancel();
    super.dispose();
  }

  void _start() {
    _run?.cancel();
    _log.clear();
    _run = _courier.send(_image).listen((next) {
      setState(() {
        if (next.phase != _progress.phase) _log.insert(0, _describe(next));
        _progress = next;
      });
    });
  }

  String _describe(UpdateProgress p) {
    final at = '${(p.sent / 1024).toStringAsFixed(1)} KB';
    return switch (p.phase) {
      UpdatePhase.connecting => 'Connecting to the device',
      UpdatePhase.sending =>
        p.sent == 0 ? 'Sending from the start' : 'Continuing from $at',
      UpdatePhase.reconnecting => 'Connection lost near $at',
      UpdatePhase.verifying => 'Checking the full image',
      UpdatePhase.done => 'New firmware installed',
      UpdatePhase.failed => p.error ?? 'Update failed',
      UpdatePhase.idle => '',
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = _progress;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Text('Firmware update',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                const Text('Simulated device, 160 KB image'),
                const SizedBox(height: 28),
                Center(
                  child: SizedBox.square(
                    dimension: 220,
                    child: CustomPaint(
                      painter: _RingPainter(p.fraction, p.phase),
                      child: Center(
                        child: Text('${(p.fraction * 100).floor()}%',
                            style: const TextStyle(
                                fontSize: 46, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: p.running ? _courier.cancel : _start,
                  style: FilledButton.styleFrom(
                    backgroundColor: p.running ? coal : orange,
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: Text(p.running
                      ? 'Pause update'
                      : p.phase == UpdatePhase.failed
                          ? 'Continue update'
                          : 'Start update'),
                ),
                const SizedBox(height: 28),
                _Knob(
                  label: 'Radio noise',
                  value: _device.noise,
                  max: 0.6,
                  onChanged: (v) => setState(() => _device.noise = v),
                ),
                _Knob(
                  label: 'Disconnects',
                  value: _device.dropRate,
                  max: 0.2,
                  onChanged: (v) => setState(() => _device.dropRate = v),
                ),
                const SizedBox(height: 12),
                Text(
                  'Resent chunks: ${p.retries}, reconnects: ${p.reconnects}, '
                  'chunk size: ${p.chunkSize} bytes',
                  style: TextStyle(color: coal.withAlpha(190)),
                ),
                const SizedBox(height: 16),
                for (final line in _log.take(8))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(line),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Knob extends StatelessWidget {
  const _Knob({
    required this.label,
    required this.value,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          SizedBox(width: 120, child: Text(label)),
          Expanded(child: Slider(value: value, max: max, onChanged: onChanged)),
          SizedBox(
            width: 48,
            child: Text('${(value * 100).round()}%', textAlign: TextAlign.end),
          ),
        ],
      );
}

/// Progress drawn as 60 blocks, like pages of flash memory being filled.
class _RingPainter extends CustomPainter {
  _RingPainter(this.fraction, this.phase);
  final double fraction;
  final UpdatePhase phase;

  @override
  void paint(Canvas canvas, Size size) {
    const blocks = 60;
    final centre = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    final active = switch (phase) {
      UpdatePhase.reconnecting || UpdatePhase.failed => coal,
      UpdatePhase.done => teal,
      _ => orange,
    };
    for (var i = 0; i < blocks; i++) {
      final direction = Offset.fromDirection(-pi / 2 + 2 * pi * i / blocks);
      canvas.drawLine(
        centre + direction * (outer - 22),
        centre + direction * outer,
        Paint()
          ..strokeWidth = 6
          ..color = i < fraction * blocks ? active : const Color(0xFFEBE3D3),
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fraction != fraction || old.phase != phase;
}
