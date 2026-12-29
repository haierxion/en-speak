import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';

import '../core.dart';
import '../prompts.dart';
import 'audio_trim.dart';
import 'edge_tts_client.dart';
import 'tts_diag.dart';

/// 微软 Edge 神经语音合成（持久 WebSocket 连接：和桌面版一样握手一次反复用）
class TtsService {
  static final EdgeTtsClient _client = EdgeTtsClient();

  static Future<Uint8List> synth(String text, String voice, int ratePercent) {
    return _client.synth(text, voice, ratePercent);
  }

  /// 预热：提前连上朗读服务，省掉第一句的握手时间
  static Future<void> warm(String voice) => _client.warm(voice);

  /// 确保朗读连接在线（用户开始打字 / 开始录音时调用，避免发送时才发现连接已断）
  static Future<void> ensureConnected() => _client.ensureConnected();
}

/// 一次朗读会话：边收流式文字边切句 → 立即合成（并发预取）→ 按顺序播放，句间按 sentence_gap 停顿
class TtsSession {
  final TtsSpeaker speaker;
  final AppState st;
  final int gen;
  final void Function()? onFirstAudio;
  final String langId;
  final String voice;
  final int ratePercent;
  final int gapMs;

  final StringBuffer _buf = StringBuffer();
  final List<Future<String>> _audioFutures = [];
  final List<MapEntry<String, Completer<String>>> _synthQueue = [];
  final Map<String, String> _fallbackMp3 = {}; // 裁剪后的 wav 路径 → 原始 mp3 路径（播 wav 失败时回退）
  final List<Completer<void>> _waiters = [];
  int _inflight = 0;
  bool _closed = false;
  bool _firstPlayed = false;
  final DateTime _t0 = DateTime.now();
  int _logMs() => DateTime.now().difference(_t0).inMilliseconds;

  TtsSession._(this.speaker, this.st, this.gen, {this.onFirstAudio})
      : langId = st.aiLang,
        voice = (st.cfg['voice'] ?? '').toString(),
        ratePercent = int.tryParse('${st.cfg['rate']}') ?? 15,
        gapMs = ((double.tryParse('${st.cfg['sentence_gap']}') ?? 0.10) * 1000).round() {
    TtsDiag.add('session start rate=$ratePercent% gap=${gapMs}ms voice=$voice');
  }

  void _notify() {
    for (final w in _waiters) {
      if (!w.isCompleted) w.complete();
    }
    _waiters.clear();
  }

  Future<void> _waitChange() {
    final c = Completer<void>();
    _waiters.add(c);
    return c.future;
  }

  /// 收到一段流式文字（老师回复的增量）
  void addText(String delta) {
    if (_closed || delta.isEmpty) return;
    _buf.write(delta);
    _drain(flush: false);
  }

  /// 文字流结束
  void close() {
    if (_closed) return;
    _drain(flush: true);
    _closed = true;
    _notify();
  }

  /// 中止（切换/打断时）
  void abort() {
    _closed = true;
    _notify();
  }

  void _drain({required bool flush}) {
    var text = _buf.toString();
    while (text.isNotEmpty) {
      final idx = _boundary(text, flush: flush);
      if (idx <= 0) break;
      final raw = text.substring(0, idx);
      text = text.substring(idx);
      _consume(raw);
    }
    _buf
      ..clear()
      ..write(text);
  }

  /// 找第一个完整句子/行的结束位置（含结尾字符）；flush=true 时把剩余全部吐出
  int _boundary(String s, {required bool flush}) {
    for (int i = 0; i < s.length; i++) {
      final ch = s[i];
      if (ch == '\n') return i + 1;
      if ('。！？؟'.contains(ch)) return i + 1;
      if ('.!?'.contains(ch)) {
        if (i + 1 < s.length) {
          final nx = s[i + 1];
          if (nx == '\n' || nx == ' ' || nx == '\t') return i + 2;
        } else if (flush) {
          return i + 1;
        }
      }
    }
    if (flush) return s.length;
    return -1;
  }

  /// 一句原文 → ttsClean（去 markdown / Fix→Correction / 跳过 Note 和中文解释）→ 入队合成
  void _consume(String raw) {
    final cleaned = ttsClean(raw, langId);
    if (cleaned.trim().isEmpty) return;
    for (final s in splitSentences(cleaned)) {
      final c = Completer<String>();
      _synthQueue.add(MapEntry(s, c));
      _audioFutures.add(c.future);
    }
    if (_audioFutures.isNotEmpty) _notify();
    _pump();
  }

  void _pump() {
    while (_inflight < 3 && _synthQueue.isNotEmpty) {
      final item = _synthQueue.removeAt(0);
      _inflight++;
      final t = _logMs();
      TtsService.synth(item.key, voice, ratePercent).then((bytes) async {
        try {
          final f = File('${st.tmpDir}/tts_${DateTime.now().microsecondsSinceEpoch}.mp3');
          await f.writeAsBytes(bytes, flush: true);
          final short = item.key.length > 28 ? item.key.substring(0, 28) : item.key;
          // 裁掉 edge-tts 自带的 ~0.2s 首静音 + ~0.8s 尾静音，否则句间停顿永远是 1 秒多
          final tTrim = _logMs();
          final wavPath = f.path.replaceAll('.mp3', '.wav');
          final trimmed = await AudioTrim.trimMp3(f.path, wavPath);
          final outPath = trimmed ?? f.path;
          if (trimmed != null) {
            _fallbackMp3[trimmed] = f.path; // 保留 mp3 以便回退
          }
          TtsDiag.add('synth ok ${_logMs() - t}ms (${item.key.length}ch, trim ${_logMs() - tTrim}ms${trimmed == null ? ' FAILED→mp3' : '→wav'}) "$short…"');
          if (!item.value.isCompleted) item.value.complete(outPath);
        } catch (e) {
          TtsDiag.add('write fail: $e');
          if (!item.value.isCompleted) item.value.complete('');
        }
      }).catchError((e) {
        TtsDiag.add('synth FAIL ${_logMs() - t}ms: $e');
        if (!item.value.isCompleted) item.value.complete('');
      }).whenComplete(() {
        _inflight--;
        _pump();
      });
    }
  }

  Future<void> run() async {
    final player = speaker._player;
    try {
      int index = 0;
      while (true) {
        // 等下一句出现（或流结束）
        while (index >= _audioFutures.length && !_closed) {
          await _waitChange();
        }
        if (gen != speaker._gen) break;
        if (index >= _audioFutures.length && _closed) break;
        final path = await _audioFutures[index];
        if (gen != speaker._gen) break;
        index++;
        if (path.isEmpty) continue;
        try {
          try {
            await player.setFilePath(path);
          } catch (e) {
            TtsDiag.add('setFilePath 失败: $e');
            final fb = _fallbackMp3[path];
            if (fb != null && fb != path) {
              TtsDiag.add('回退播放原 mp3');
              await player.setFilePath(fb);
            } else {
              rethrow;
            }
          }
          if (gen != speaker._gen) break;
          if (!_firstPlayed) {
            _firstPlayed = true;
            TtsDiag.add('first audio start at ${_logMs()}ms');
            onFirstAudio?.call();
          }
          TtsDiag.add('play #$index begin at ${_logMs()}ms');
          await player.play();
          // 等这一句播完（或被打断）
          var waited = 0;
          while (gen == speaker._gen) {
            if (player.processingState == ProcessingState.completed) break;
            await Future.delayed(const Duration(milliseconds: 50));
            waited += 50;
            if (waited > 120000) break;
          }
        } catch (e) {
          TtsDiag.add('play err: $e');
        }
        if (gen != speaker._gen) break;
        final moreComing = index < _audioFutures.length || !_closed;
        TtsDiag.add('sentence #$index done at ${_logMs()}ms${moreComing ? ', gap ${gapMs}ms' : ''}');
        if (moreComing) {
          await Future.delayed(Duration(milliseconds: gapMs));
        }
      }
    } finally {
      if (gen == speaker._gen) {
        speaker._busy = false;
        speaker.onStateChanged?.call();
      }
      try {
        await player.stop();
      } catch (_) {}
      TtsDiag.add('run end at ${_logMs()}ms');
    }
  }
}

/// 朗读播放器
class TtsSpeaker {
  final AudioPlayer _player = AudioPlayer();
  int _gen = 0;
  bool _busy = false;
  TtsSession? _current;
  void Function()? onStateChanged;

  bool get busy => _busy;

  Future<void> stop() async {
    _gen++;
    _current?.abort();
    _current = null;
    try {
      await _player.stop();
    } catch (_) {}
    if (_busy) {
      _busy = false;
      onStateChanged?.call();
    }
  }

  /// 开始一次流式朗读会话：边收文字边 addText，结束时 close()
  TtsSession startSession(AppState st, {void Function()? onFirstAudio}) {
    AudioTrim.setMode('playback'); // iOS：朗读走 .playback 类别（不受静音拨片影响）
    final gen = ++_gen;
    final s = TtsSession._(this, st, gen, onFirstAudio: onFirstAudio);
    _current = s;
    _busy = true;
    onStateChanged?.call();
    try {
      _player.stop();
    } catch (_) {}
    s.run().whenComplete(() {
      if (identical(_current, s)) _current = null;
    });
    return s;
  }

  /// 一次性朗读一段老师回复（朗读按钮 / 不自动朗读时的兜底）
  Future<void> speak(AppState st, String rawText, {void Function()? onFirstAudio}) async {
    final s = startSession(st, onFirstAudio: onFirstAudio);
    s.addText(rawText);
    s.close();
    await Future<void>.delayed(const Duration(milliseconds: 80));
  }
}
