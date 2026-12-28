import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:record/record.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../core.dart';

/// 录音（16kHz 单声道 WAV）
class RecorderService {
  final AudioRecorder _rec = AudioRecorder();

  Future<bool> hasPermission() => _rec.hasPermission();

  Future<void> start(String dir) async {
    final path = '$dir/rec_${DateTime.now().millisecondsSinceEpoch}.wav';
    await _rec.start(
      const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1),
      path: path,
    );
  }

  Future<String?> stop() async {
    try {
      return await _rec.stop();
    } catch (_) {
      return null;
    }
  }

  Future<void> cancel() async {
    try {
      await _rec.cancel();
    } catch (_) {}
  }

  Future<void> dispose() async {
    try {
      await _rec.dispose();
    } catch (_) {}
  }
}

/// WAV (PCM16) → Float32 采样（-1..1）
Float32List wavToSamples(Uint8List bytes) {
  if (bytes.length < 44) return Float32List(0);
  final bd = ByteData.sublistView(bytes);
  var pos = 12;
  while (pos + 8 <= bytes.length) {
    final id = String.fromCharCodes(bytes.sublist(pos, pos + 4));
    final size = bd.getUint32(pos + 4, Endian.little);
    if (id == 'data') {
      final start = pos + 8;
      var end = start + size;
      if (end > bytes.length) end = bytes.length;
      final n = (end - start) ~/ 2;
      final out = Float32List(n);
      for (int i = 0; i < n; i++) {
        out[i] = bd.getInt16(start + i * 2, Endian.little) / 32768.0;
      }
      return out;
    }
    pos += 8 + size + (size.isOdd ? 1 : 0);
  }
  return Float32List(0);
}

/// 本地 Whisper 语音识别（sherpa-onnx，模型文件从 hf-mirror 下载）
class WhisperService {
  /// 每档模型的 3 个文件（encoder / decoder / tokens）及大约字节数（用于进度显示）
  static const Map<String, List<List<dynamic>>> modelFiles = {
    'tiny': [
      ['encoder', 'tiny-encoder.onnx', 37647080],
      ['decoder', 'tiny-decoder.onnx', 114505801],
      ['tokens', 'tiny-tokens.txt', 816730],
    ],
    'base': [
      ['encoder', 'base-encoder.onnx', 95087154],
      ['decoder', 'base-decoder.onnx', 196548998],
      ['tokens', 'base-tokens.txt', 816730],
    ],
    'small': [
      ['encoder', 'small-encoder.onnx', 409528992],
      ['decoder', 'small-decoder.onnx', 559127829],
      ['tokens', 'small-tokens.txt', 816730],
    ],
  };

  static const List<String> mirrors = [
    'https://hf-mirror.com',
    'https://huggingface.co',
  ];

  static String modelDir(AppState st, String size) => '${st.appDir}/models/whisper/$size';

  static bool isDownloaded(AppState st, String size) {
    final files = modelFiles[size];
    if (files == null) return false;
    final dir = modelDir(st, size);
    for (final f in files) {
      final file = File('$dir/${f[1]}');
      if (!file.existsSync() || file.lengthSync() < 1000) return false;
    }
    return true;
  }

  static String? downloadedSize(AppState st) {
    for (final size in ['base', 'tiny', 'small']) {
      if (isDownloaded(st, size)) return size;
    }
    return null;
  }

  /// 下载某档模型：逐文件下载（支持续传：先写 .part 再改名），onProgress(0..1)
  static Future<void> download(AppState st, String size, void Function(double progress, String status) onProgress) async {
    final files = modelFiles[size];
    if (files == null) throw Exception('未知模型');
    final dir = Directory(modelDir(st, size));
    await dir.create(recursive: true);
    double total = 0;
    for (final f in files) {
      total += (f[2] as int).toDouble();
    }
    double doneBase = 0;
    for (final f in files) {
      final name = f[1] as String;
      final expected = (f[2] as int);
      final target = File('${dir.path}/$name');
      if (target.existsSync() && target.lengthSync() >= expected * 0.98) {
        doneBase += expected;
        continue;
      }
      var ok = false;
      Object? lastErr;
      for (final mirror in mirrors) {
        final url = '$mirror/csukuangfj/sherpa-onnx-whisper-$size/resolve/main/$name';
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 25);
        IOSink? sink;
        try {
          final req = await client.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 30));
          req.followRedirects = true;
          final resp = await req.close().timeout(const Duration(seconds: 60));
          if (resp.statusCode != 200) {
            lastErr = 'HTTP ${resp.statusCode}';
            await resp.drain<void>();
            client.close(force: true);
            continue;
          }
          final part = File('${dir.path}/$name.part');
          sink = part.openWrite();
          var got = 0;
          await for (final chunk in resp) {
            sink.add(chunk);
            got += chunk.length;
            final prog = ((doneBase + got) / total).clamp(0.0, 1.0);
            onProgress(prog, name);
          }
          await sink.flush();
          await sink.close();
          sink = null;
          client.close(force: true);
          if (part.existsSync() && part.lengthSync() >= expected * 0.9) {
            if (target.existsSync()) target.deleteSync();
            await part.rename(target.path);
            ok = true;
            break;
          } else {
            lastErr = '文件不完整';
          }
        } catch (e) {
          lastErr = e;
          try {
            await sink?.close();
          } catch (_) {}
          client.close(force: true);
        }
      }
      if (!ok) throw Exception('下载 $name 失败：$lastErr');
      doneBase += expected;
      onProgress(((doneBase) / total).clamp(0.0, 1.0), name);
    }
  }

  sherpa.OfflineRecognizer? _rec;
  String? _loadedKey;
  bool loading = false;

  /// 加载（或切换）当前配置的 Whisper 模型；返回是否可用
  Future<void> ensureLoaded(AppState st) async {
    final size = (st.cfg['whisper_size'] ?? 'base').toString();
    final dir = modelDir(st, size);
    final langCode = (K.lang(st.userLang)['whisper'] ?? 'en').toString();
    final key = '$dir|$langCode';
    if (_rec != null && _loadedKey == key) return;
    if (!isDownloaded(st, size)) {
      throw Exception(st.tr('还没有下载 $size 语音识别模型，请到「设置 → 语音识别」下载（或先换更小的模型）', 'The $size speech model is not downloaded yet. Go to Settings → Speech recognition to download it.'));
    }
    loading = true;
    _rec?.free();
    _rec = null;
    _loadedKey = null;
    try {
      sherpa.initBindings();
      final config = sherpa.OfflineRecognizerConfig(
        model: sherpa.OfflineModelConfig(
          whisper: sherpa.OfflineWhisperModelConfig(
            encoder: '$dir/$size-encoder.onnx',
            decoder: '$dir/$size-decoder.onnx',
            language: langCode,
            task: 'transcribe',
            tailPaddings: -1,
          ),
          tokens: '$dir/$size-tokens.txt',
          numThreads: 4,
          provider: 'cpu',
          debug: false,
        ),
      );
      _rec = sherpa.OfflineRecognizer(config);
      _loadedKey = key;
    } finally {
      loading = false;
    }
  }

  Future<String> transcribe(AppState st, Float32List samples) async {
    if (samples.length < 1600) return '';
    await ensureLoaded(st);
    final rec = _rec;
    if (rec == null) return '';
    final stream = rec.createStream();
    try {
      stream.acceptWaveform(samples: samples, sampleRate: 16000);
      rec.decode(stream);
      return rec.getResult(stream).text.trim();
    } finally {
      stream.free();
    }
  }
}
