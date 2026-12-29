import 'dart:io';
import 'package:en_speak/services/edge_tts_client.dart';

Future<void> main() async {
  final c = EdgeTtsClient();
  // 预热一次（模拟 App 启动 warm）
  await c.synth('Hi.', 'en-US-AriaNeural', 15);
  final cases = [
    ['en', 'en-US-AriaNeural', 'Hello! How are you today?'],
    ['de', 'de-DE-TanjaNeural', 'Hallo! Wie geht es dir heute?'],
    ['fr', 'fr-FR-YvetteNeural', "Bonjour ! Comment vas-tu aujourd'hui ?"],
    ['ja', 'ja-JP-NanamiNeural', 'こんにちは！今日は元気ですか？'],
    ['es', 'es-ES-ElviraNeural', '¡Hola! ¿Cómo estás hoy?'],
    ['ru', 'ru-RU-SvetlanaNeural', 'Привет! Как у тебя дела сегодня?'],
  ];
  for (final cs in cases) {
    final t = DateTime.now();
    final bytes = await c.synth(cs[2], cs[1], 15);
    final ms = DateTime.now().difference(t).inMilliseconds;
    stdout.writeln('${cs[0]}: ${ms}ms, ${bytes.length}B, voice=${cs[1]}');
  }
  exit(0);
}
