import 'package:flutter/services.dart';

/// 原生音频裁剪：用 Android MediaCodec 解码 MP3 并裁掉首尾静音，输出 WAV（PCM16）
/// （edge-tts 的 MP3 每句自带 ~0.8s 尾静音 + ~0.2s 首静音，不裁剪的话句间停顿永远是 1 秒多）
class AudioTrim {
  static const MethodChannel _ch = MethodChannel('enspeak/audio');

  static Future<String?> trimMp3(String mp3Path, String wavPath, {int marginMs = 30}) async {
    try {
      return await _ch.invokeMethod<String>('trimMp3', {
        'input': mp3Path,
        'output': wavPath,
        'marginMs': marginMs,
      });
    } catch (_) {
      return null;
    }
  }
}
