import 'dart:io';

import 'package:flutter/services.dart';

import 'tts_diag.dart';

/// 原生音频通道 `enspeak/audio`（Android: MainActivity.kt / iOS: AppDelegate.swift）
///  - trimMp3：用系统解码器把 edge-tts 的 MP3 解码并裁掉首尾静音，输出 WAV（PCM16）
///    （edge-tts 每句自带 ~0.2s 首静音 + ~0.8s 尾静音，不裁剪的话句间停顿永远是 1 秒多）
///  - setMode：iOS 音频会话模式（'record' 录音并强制外放；'playback' 朗读不受静音拨片影响）；Android 忽略
class AudioTrim {
  static const MethodChannel _ch = MethodChannel('enspeak/audio');

  static Future<String?> trimMp3(String mp3Path, String wavPath, {int marginMs = 30}) async {
    try {
      final out = await _ch.invokeMethod<String>('trimMp3', {
        'input': mp3Path,
        'output': wavPath,
        'marginMs': marginMs,
      });
      if (out == null || out.isEmpty) {
        TtsDiag.add('trim: 返回空，改播原 mp3');
        return null;
      }
      final f = File(out);
      if (!f.existsSync() || f.lengthSync() <= 44) {
        TtsDiag.add('trim: 产物缺失/为空 (${f.existsSync() ? f.lengthSync() : -1}B)，改播原 mp3');
        return null;
      }
      return out;
    } catch (e) {
      TtsDiag.add('trim FAILED: $e');
      return null;
    }
  }

  static Future<void> setMode(String mode) async {
    if (!Platform.isIOS) return;
    try {
      await _ch.invokeMethod<void>('audioMode', mode);
      TtsDiag.add('audioMode($mode) ok');
    } catch (e) {
      TtsDiag.add('audioMode($mode) FAILED: $e');
    }
  }
}
