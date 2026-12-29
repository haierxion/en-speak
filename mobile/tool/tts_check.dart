import 'dart:io';
import 'package:edge_tts/edge_tts.dart';

Future<void> main() async {
  final comm = Communicate(text: 'Hello! This is a quick test of the voice.', voice: 'en-US-AriaNeural', rate: '+15%');
  final bytes = await comm.toBytes().timeout(const Duration(seconds: 40));
  File(r'D:\flutter_dl\tts_check.mp3').writeAsBytesSync(bytes);
  stdout.writeln('OK bytes=${bytes.length} head=${bytes.sublist(0, 4)}');
  final comm2 = Communicate(text: '你好，这是一句中文朗读测试。', voice: 'zh-CN-XiaoxiaoNeural', rate: '+15%');
  final b2 = await comm2.toBytes().timeout(const Duration(seconds: 40));
  stdout.writeln('OK zh bytes=${b2.length}');
  exit(0);
}
