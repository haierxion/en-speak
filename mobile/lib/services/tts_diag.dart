import 'package:flutter/foundation.dart' show debugPrint;

/// TTS 诊断日志：记录朗读每一步（音频会话 / 网络合成 / 静音裁剪 / 播放）的结果，
/// Release 包也会保存在内存里，可在「设置 → 语音诊断」里查看/复制。
class TtsDiag {
  static final List<String> logs = [];

  static String _two(int n) => n.toString().padLeft(2, '0');

  static void add(String s) {
    final t = DateTime.now();
    final line = '[${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}] $s';
    logs.add(line);
    if (logs.length > 300) logs.removeAt(0);
    debugPrint('[TTS] $s');
  }

  static void clear() => logs.clear();
  static String dump() => logs.join('\n');
}
