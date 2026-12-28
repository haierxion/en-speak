import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:edge_tts/edge_tts.dart' as edge;
import 'package:just_audio/just_audio.dart';

import '../core.dart';
import '../prompts.dart';

/// 微软 Edge 神经语音合成（内置 edge_tts 包已打上 Sec-MS-GEC v2 补丁）
class TtsService {
  static Future<Uint8List> synth(String text, String voice, int ratePercent) async {
    final rate = '${ratePercent >= 0 ? '+' : ''}$ratePercent%';
    final comm = edge.Communicate(text: text, voice: voice, rate: rate, pitch: '+0Hz', volume: '+0%');
    final bytes = await comm.toBytes().timeout(const Duration(seconds: 30));
    if (bytes.isEmpty) throw Exception('朗读没有返回音频');
    return bytes;
  }
}

/// 逐句朗读播放器：边合成边播放（预取下一句），句间按 sentence_gap 停顿；可随时打断
class TtsSpeaker {
  final AudioPlayer _player = AudioPlayer();
  int _gen = 0;
  bool _busy = false;
  void Function()? onStateChanged;

  bool get busy => _busy;

  Future<void> stop() async {
    _gen++;
    try {
      await _player.stop();
    } catch (_) {}
    if (_busy) {
      _busy = false;
      onStateChanged?.call();
    }
  }

  /// 朗读一段老师回复（自动清洗 + 切句）。onFirstAudio：第一句开始播放时回调
  Future<void> speak(AppState st, String rawText, {void Function()? onFirstAudio}) async {
    final langId = st.aiLang;
    final cleaned = ttsClean(rawText, langId);
    final sentences = splitSentences(cleaned);
    if (sentences.isEmpty) return;
    final voice = (st.cfg['voice'] ?? '').toString();
    final rate = int.tryParse('${st.cfg['rate']}') ?? 15;
    final gapMs = ((double.tryParse('${st.cfg['sentence_gap']}') ?? 0.10) * 1000).round();
    final myGen = ++_gen;
    await _player.stop();
    _busy = true;
    onStateChanged?.call();

    Future<String> synthToFile(int i) async {
      try {
        final bytes = await TtsService.synth(sentences[i], voice, rate);
        final f = File('${st.tmpDir}/tts_${DateTime.now().microsecondsSinceEpoch}_$i.mp3');
        await f.writeAsBytes(bytes, flush: true);
        return f.path;
      } catch (_) {
        return '';
      }
    }

    final futures = <Future<String>>[];
    final prefetch = 2;
    for (int i = 0; i < sentences.length && i < prefetch; i++) {
      futures.add(synthToFile(i));
    }
    var played = false;
    try {
      for (int i = 0; i < sentences.length; i++) {
        if (myGen != _gen) return;
        final path = await futures[i];
        if (i + prefetch < sentences.length) futures.add(synthToFile(i + prefetch));
        if (myGen != _gen) return;
        if (path.isEmpty) continue;
        try {
          await _player.setFilePath(path);
          if (myGen != _gen) return;
          if (!played) {
            played = true;
            onFirstAudio?.call();
          }
          await _player.play();
          // 等这一句播完（或被打断）
          var waited = 0;
          while (myGen == _gen) {
            if (_player.processingState == ProcessingState.completed) break;
            await Future.delayed(const Duration(milliseconds: 70));
            waited += 70;
            if (waited > 90000) break;
          }
        } catch (_) {}
        if (myGen != _gen) return;
        if (i < sentences.length - 1) await Future.delayed(Duration(milliseconds: gapMs));
      }
    } finally {
      if (myGen == _gen) {
        _busy = false;
        onStateChanged?.call();
      }
      try {
        await _player.stop();
      } catch (_) {}
    }
  }
}
