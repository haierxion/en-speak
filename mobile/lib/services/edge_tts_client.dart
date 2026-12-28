import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../edge_tts_drm_v2.dart' show generateSecMsGecV2;

class EdgeTtsError implements Exception {
  final String message;
  EdgeTtsError(this.message);
  @override
  String toString() => message;
}

/// 持久连接的 edge-tts 客户端（对应桌面版 EdgeTTS 类）：
/// 启动时握手一次，之后每句复用同一条 WebSocket（每次合成 = 一个 turn），省去每句 0.6~1.5s 的握手开销。
class EdgeTtsClient {
  static const String _token = '6A5AA1D4EAFF4E9FB37E23D68491D6F4';
  static const String _gecVersion = '2-143.0.3650.75';
  static const String _audioFormat = 'audio-24khz-48kbitrate-mono-mp3';
  static const String _wssBase = 'wss://speech.platform.bing.com/consumer/speech/synthesize/readaloud/edge/v1';
  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0';

  final Random _rnd = Random.secure();
  WebSocket? _ws;
  Future<void> _lock = Future.value();
  BytesBuilder? _audio;
  Completer<Uint8List>? _turn;
  int _turnSeq = 0;

  String _uuidHex() => List.generate(32, (_) => _rnd.nextInt(16).toRadixString(16)).join();
  String _muid() => _uuidHex().toUpperCase();

  static const List<String> _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const List<String> _mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String _timestamp() {
    final t = DateTime.now().toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${_wd[t.weekday - 1]} ${_mo[t.month - 1]} ${two(t.day)} ${t.year} ${two(t.hour)}:${two(t.minute)}:${two(t.second)} GMT+0000 (Coordinated Universal Time)';
  }

  Future<T> _locked<T>(Future<T> Function() action) async {
    final prev = _lock;
    final done = Completer<void>();
    _lock = done.future;
    await prev;
    try {
      return await action();
    } finally {
      done.complete();
    }
  }

  Future<void> _close() async {
    final ws = _ws;
    _ws = null;
    try {
      await ws?.close();
    } catch (_) {}
    final t = _turn;
    _turn = null;
    _audio = null;
    if (t != null && !t.isCompleted) {
      t.completeError(EdgeTtsError('朗读连接已关闭'));
    }
  }

  Future<void> _connect() async {
    await _close();
    final gec = generateSecMsGecV2();
    final url = '$_wssBase?TrustedClientToken=$_token&ConnectionId=${_uuidHex()}'
        '&Sec-MS-GEC=$gec&Sec-MS-GEC-Version=$_gecVersion';
    final httpClient = HttpClient()..userAgent = null;
    final ws = await WebSocket.connect(
      url,
      headers: {
        'Pragma': 'no-cache',
        'Cache-Control': 'no-cache',
        'Origin': 'chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold',
        'User-Agent': _userAgent,
        'Accept-Encoding': 'gzip, deflate, br, zstd',
        'Accept-Language': 'en-US,en;q=0.9',
        'Cookie': 'muid=${_muid()};',
      },
      compression: CompressionOptions.compressionDefault,
      customClient: httpClient,
    );
    ws.add('X-Timestamp:${_timestamp()}\r\n'
        'Content-Type:application/json; charset=utf-8\r\n'
        'Path:speech.config\r\n\r\n'
        '{"context":{"synthesis":{"audio":{"metadataoptions":{"sentenceBoundaryEnabled":"false","wordBoundaryEnabled":"false"},"outputFormat":"$_audioFormat"}}}}');
    ws.listen(_onMessage, onError: _onError, onDone: _onDone, cancelOnError: false);
    _ws = ws;
  }

  void _onMessage(dynamic msg) {
    final turn = _turn;
    if (msg is String) {
      if (msg.contains('Path:turn.end')) {
        final bytes = _audio?.toBytes() ?? Uint8List(0);
        _turn = null;
        _audio = null;
        if (turn != null && !turn.isCompleted) turn.complete(bytes);
      }
      return;
    }
    if (msg is List<int>) {
      final data = msg;
      if (data.length < 2) return;
      final headerLen = (data[0] << 8) | data[1];
      if (data.length < 2 + headerLen) return;
      final header = utf8.decode(data.sublist(2, 2 + headerLen), allowMalformed: true);
      if (header.contains('Path:audio')) {
        final bodyStart = 2 + headerLen;
        if (data.length > bodyStart) _audio?.add(data.sublist(bodyStart));
      }
    }
  }

  void _onError(Object e) {
    final turn = _turn;
    _turn = null;
    _audio = null;
    _ws = null;
    if (turn != null && !turn.isCompleted) turn.completeError(EdgeTtsError('朗读连接出错：$e'));
  }

  void _onDone() {
    final turn = _turn;
    _turn = null;
    _audio = null;
    _ws = null;
    if (turn != null && !turn.isCompleted) turn.completeError(EdgeTtsError('朗读连接被服务器关闭'));
  }

  static String _xmlEscape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String _voiceLongName(String shortName) {
    final m = RegExp(r'^([a-z]{2,})-([A-Z]{2,})-(.+Neural)$').firstMatch(shortName);
    if (m == null) return shortName;
    return 'Microsoft Server Speech Text to Speech Voice (${m.group(1)}-${m.group(2)}, ${m.group(3)})';
  }

  Future<Uint8List> _synthOnce(String text, String voice, int ratePercent) async {
    var ws = _ws;
    if (ws == null || ws.readyState != WebSocket.open) {
      await _connect();
      ws = _ws!;
    }
    final rate = '${ratePercent >= 0 ? '+' : ''}$ratePercent%';
    final ssml = "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='en-US'>"
        "<voice name='${_voiceLongName(voice)}'>"
        "<prosody pitch='+0Hz' rate='$rate' volume='+0%'>${_xmlEscape(text)}</prosody></voice></speak>";
    final turn = Completer<Uint8List>();
    _turn = turn;
    _audio = BytesBuilder(copy: false);
    final seq = ++_turnSeq;
    ws.add('X-RequestId:${_uuidHex()}\r\n'
        'Content-Type:application/ssml+xml\r\n'
        'X-Timestamp:${_timestamp()}Z\r\n'
        'Path:ssml\r\n\r\n'
        '$ssml');
    final bytes = await turn.future.timeout(const Duration(seconds: 25));
    if (bytes.isEmpty) throw EdgeTtsError('朗读服务没有返回音频（#$seq）');
    return bytes;
  }

  /// 合成一句话为 MP3 字节；连接失效自动重连重试一次
  Future<Uint8List> synth(String text, String voice, int ratePercent) {
    return _locked(() async {
      Object? lastErr;
      for (int attempt = 0; attempt < 2; attempt++) {
        try {
          return await _synthOnce(text, voice, ratePercent);
        } catch (e) {
          lastErr = e;
          await _close();
          if (attempt == 1) break;
        }
      }
      throw lastErr is EdgeTtsError ? lastErr : EdgeTtsError('朗读失败：$lastErr');
    });
  }

  /// 确保连接存在（空闲被服务器断开时提前重连，不发合成请求）
  Future<void> ensureConnected() {
    return _locked(() async {
      final ws = _ws;
      if (ws == null || ws.readyState != WebSocket.open) {
        try {
          await _connect();
        } catch (_) {}
      }
    });
  }

  /// 启动预热：提前建立连接（让第一句语音更快出声）
  Future<void> warm(String voice) async {
    try {
      await synth('Hi.', voice, 0);
    } catch (_) {}
  }

  Future<void> dispose() => _close();
}
