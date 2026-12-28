import 'dart:io';
import 'package:en_speak/services/edge_tts_client.dart';

Future<void> main() async {
  final c = EdgeTtsClient();
  var t = DateTime.now();
  final a = await c.synth('Hello! This is a test of the persistent connection.', 'en-US-AriaNeural', 15);
  stdout.writeln('first : ${a.length}B in ${DateTime.now().difference(t).inMilliseconds}ms');
  t = DateTime.now();
  final b = await c.synth('Second sentence reuses the same websocket.', 'en-US-AriaNeural', 15);
  stdout.writeln('second: ${b.length}B in ${DateTime.now().difference(t).inMilliseconds}ms');
  const text = 'This sentence is used to compare the speaking rate setting.';
  final slow = await c.synth(text, 'en-US-AriaNeural', -20);
  final fast = await c.synth(text, 'en-US-AriaNeural', 30);
  double sec(int n) => n * 8 / 48000;
  stdout.writeln('rate -20%: ${slow.length}B ≈ ${sec(slow.length).toStringAsFixed(2)}s | rate +30%: ${fast.length}B ≈ ${sec(fast.length).toStringAsFixed(2)}s');
  exit(0);
}
