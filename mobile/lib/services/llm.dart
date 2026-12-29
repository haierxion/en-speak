import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core.dart';
import '../prompts.dart';

class LlmException implements Exception {
  final String message;

  /// 是否值得自动重试（网络抖动 / 超时 / 服务端 429、5xx）
  final bool retryable;
  LlmException(this.message, {this.retryable = false});
  @override
  String toString() => message;
}

/// 统一的 LLM 调用（10 家服务商 + 自定义接口）：OpenAI 兼容 / Anthropic 原生 / Ollama
class LlmService {
  static String? _modelOf(AppState st, Map prov) {
    final saved = (st.cfg['provider_models'][prov['id']] ?? '').toString().trim();
    if (saved.isNotEmpty) return saved;
    final models = (prov['models'] as List? ?? []);
    return models.isEmpty ? null : models.first.toString();
  }

  static LlmException _httpError(Map prov, int code, String body) {
    final name = prov['name'];
    var detail = '';
    try {
      final d = jsonDecode(body);
      if (d is Map) {
        final e = d['error'];
        if (e is Map) {
          detail = (e['message'] ?? '').toString();
        } else if (e is String) {
          detail = e;
        }
      }
    } catch (_) {}
    if (code == 401) return LlmException('$name API Key 无效，请在「设置」里检查');
    if (code == 402) return LlmException('$name 账户余额不足，请到官网充值');
    if (code == 429) return LlmException('$name 请求太频繁（HTTP 429），请稍等几秒再试', retryable: true);
    if (code >= 500 && code < 600) {
      return LlmException('$name 服务端繁忙或网关超时（HTTP $code），请稍后重试', retryable: true);
    }
    final short = detail.length > 160 ? detail.substring(0, 160) : detail;
    return LlmException('$name 请求失败（HTTP $code）${short.isNotEmpty ? '：$short' : ''}');
  }

  static HttpClient _client() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 25)
    ..idleTimeout = const Duration(seconds: 30);

  static String _trimSlash(String s) => s.replaceAll(RegExp(r'/+$'), '');

  /// 给逐行流加「等下一行超时」保护：首行 25s、后续每行 25s 还没来就判定卡住
  static Stream<String> _withIdleTimeout(Stream<String> src, {Duration first = const Duration(seconds: 25), Duration idle = const Duration(seconds: 25)}) async* {
    final it = StreamIterator(src);
    var firstChunk = true;
    try {
      while (true) {
        final has = await it.moveNext().timeout(firstChunk ? first : idle);
        if (!has) break;
        firstChunk = false;
        yield it.current;
      }
    } finally {
      await it.cancel();
    }
  }

  /// 流式对话（返回增量文本）：网络抖动/超时/5xx 且还没收到任何内容时，自动重试一次
  static Stream<String> chatStream(AppState st) async* {
    var gotAny = false;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        await for (final piece in _chatStreamOnce(st)) {
          gotAny = true;
          yield piece;
        }
        return;
      } on LlmException catch (e) {
        if (gotAny || attempt == 1 || !e.retryable) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 700));
      }
    }
  }

  static Stream<String> _chatStreamOnce(AppState st) async* {
    final cfg = st.cfg;
    final prov = K.provider(cfg['provider'].toString());
    final name = prov['name'];
    final sys = buildSystemPrompt(st, st.currentScenario);
    final hist = st.msgs.length > 20 ? st.msgs.sublist(st.msgs.length - 20) : st.msgs;
    final history = hist.map((m) => {'role': m['role'].toString(), 'content': m['content'].toString()}).toList();
    final client = _client();
    try {
      // ---------- Ollama（局域网/本机） ----------
      if (prov['kind'] == 'ollama') {
        final base = _trimSlash((cfg['ollama_url'] ?? 'http://127.0.0.1:11434').toString());
        final model = (cfg['ollama_model'] ?? 'qwen2.5:3b').toString().trim();
        HttpClientRequest req;
        try {
          req = await client.postUrl(Uri.parse('$base/api/chat'));
        } on SocketException {
          throw LlmException('连不上 Ollama（$base），请确认电脑已启动 Ollama 且手机与电脑在同一局域网');
        }
        req.headers.set('content-type', 'application/json');
        req.add(utf8.encode(jsonEncode({
          'model': model,
          'messages': [
            {'role': 'system', 'content': sys},
            ...history,
          ],
          'stream': true,
        })));
        final resp = await req.close();
        if (resp.statusCode != 200) {
          final body = await utf8.decoder.bind(resp).join();
          throw LlmException('Ollama 请求失败（HTTP ${resp.statusCode}），请确认模型「$model」已下载');
        }
        await for (final line in _withIdleTimeout(resp.transform(utf8.decoder).transform(const LineSplitter()))) {
          if (line.trim().isEmpty) continue;
          try {
            final d = jsonDecode(line);
            final c = ((d['message'] ?? {})['content'] ?? '').toString();
            if (c.isNotEmpty) yield c;
          } catch (_) {}
        }
        return;
      }

      // ---------- 云端 ----------
      final key = (cfg['api_keys'][prov['id']] ?? '').toString().trim();
      if (key.isEmpty && prov['id'] != 'custom') {
        throw LlmException('还没有填写 $name 的 API Key，请到「设置」里填写');
      }
      final model = _modelOf(st, prov);
      if (model == null || model.isEmpty) {
        throw LlmException('请先在「设置」里填写 $name 的模型名');
      }

      if (prov['kind'] == 'anthropic') {
        final url = '${_trimSlash(prov['base_url'].toString())}/v1/messages';
        final req = await client.postUrl(Uri.parse(url));
        req.headers.set('content-type', 'application/json');
        req.headers.set('x-api-key', key);
        req.headers.set('anthropic-version', '2023-06-01');
        req.add(utf8.encode(jsonEncode({
          'model': model,
          'max_tokens': 1024,
          'system': sys,
          'messages': history,
          'stream': true,
        })));
        final resp = await req.close();
        if (resp.statusCode != 200) {
          final body = await utf8.decoder.bind(resp).join();
          throw _httpError(prov, resp.statusCode, body);
        }
        await for (final line in _withIdleTimeout(resp.transform(utf8.decoder).transform(const LineSplitter()))) {
          if (!line.startsWith('data: ')) continue;
          try {
            final d = jsonDecode(line.substring(6));
            if (d['type'] == 'content_block_delta') {
              final t = ((d['delta'] ?? {})['text'] ?? '').toString();
              if (t.isNotEmpty) yield t;
            }
          } catch (_) {}
        }
        return;
      }

      // OpenAI 兼容格式：DeepSeek / OpenAI / Gemini / 通义千问 / Kimi / 智谱 / 硅基流动 / 自定义
      var base = (prov['base_url'] ?? '').toString().trim();
      if (base.isEmpty) base = (cfg['custom_base_url'] ?? '').toString().trim();
      if (base.isEmpty) throw LlmException('请先在「设置」里填写接口地址（Base URL）');
      base = _trimSlash(base);
      final req = await client.postUrl(Uri.parse('$base/chat/completions'));
      req.headers.set('content-type', 'application/json');
      if (key.isNotEmpty) req.headers.set('authorization', 'Bearer $key');
      req.add(utf8.encode(jsonEncode({
        'model': model,
        'messages': [
          {'role': 'system', 'content': sys},
          ...history,
        ],
        'stream': true,
      })));
      final resp = await req.close();
      if (resp.statusCode != 200) {
        final body = await utf8.decoder.bind(resp).join();
        throw _httpError(prov, resp.statusCode, body);
      }
      await for (final line in _withIdleTimeout(resp.transform(utf8.decoder).transform(const LineSplitter()))) {
        if (!line.startsWith('data:')) continue;
        final data = line.substring(5).trim();
        if (data == '[DONE]') break;
        if (data.isEmpty) continue;
        try {
          final d = jsonDecode(data);
          final choices = d['choices'];
          if (choices is List && choices.isNotEmpty) {
            final delta = choices[0]['delta'] ?? choices[0]['message'] ?? {};
            final c = (delta['content'] ?? '').toString();
            if (c.isNotEmpty) yield c;
          }
        } catch (_) {}
      }
    } on LlmException {
      rethrow;
    } on SocketException catch (e) {
      throw LlmException('网络连接失败（${e.message}），请检查网络后重试', retryable: true);
    } on HandshakeException catch (e) {
      throw LlmException('网络安全连接失败（${e.message}），请检查网络后重试', retryable: true);
    } on HttpException catch (e) {
      throw LlmException('连接中断（${e.message}），请重试', retryable: true);
    } on TimeoutException {
      throw LlmException('$name 响应超时（网络不稳定或服务繁忙），请重试', retryable: true);
    } finally {
      client.close(force: true);
    }
  }

  /// 一次性（非流式）调用：翻译 / 生成情景 / 评分等小任务
  static Future<String> complete(AppState st, String system, String user, {int maxTokens = 1500}) async {
    final cfg = st.cfg;
    final prov = K.provider(cfg['provider'].toString());
    final name = prov['name'];
    final client = _client();
    try {
      Future<(int, String)> post(String url, Map<String, String> headers, Map<String, dynamic> body, {int timeoutSec = 120}) async {
        final req = await client.postUrl(Uri.parse(url)).timeout(Duration(seconds: timeoutSec));
        req.headers.set('content-type', 'application/json');
        headers.forEach((k, v) => req.headers.set(k, v));
        req.add(utf8.encode(jsonEncode(body)));
        final resp = await req.close().timeout(Duration(seconds: timeoutSec));
        final text = await utf8.decoder.bind(resp).join().timeout(Duration(seconds: timeoutSec));
        return (resp.statusCode, text);
      }

      if (prov['kind'] == 'ollama') {
        final base = _trimSlash((cfg['ollama_url'] ?? 'http://127.0.0.1:11434').toString());
        final model = (cfg['ollama_model'] ?? 'qwen2.5:3b').toString().trim();
        final (code, text) = await post('$base/api/chat', {}, {
          'model': model,
          'messages': [
            {'role': 'system', 'content': system},
            {'role': 'user', 'content': user},
          ],
          'stream': false,
        }, timeoutSec: 180);
        if (code != 200) throw LlmException('Ollama 请求失败（HTTP $code），请确认模型「$model」已下载');
        final d = jsonDecode(text);
        return ((d['message'] ?? {})['content'] ?? '').toString();
      }
      final key = (cfg['api_keys'][prov['id']] ?? '').toString().trim();
      if (key.isEmpty && prov['id'] != 'custom') {
        throw LlmException('还没有填写 $name 的 API Key，请到「设置」里填写');
      }
      final model = _modelOf(st, prov);
      if (model == null || model.isEmpty) throw LlmException('请先在「设置」里填写 $name 的模型名');
      if (prov['kind'] == 'anthropic') {
        final (code, text) = await post(
          '${_trimSlash(prov['base_url'].toString())}/v1/messages',
          {'x-api-key': key, 'anthropic-version': '2023-06-01'},
          {
            'model': model,
            'max_tokens': maxTokens,
            'system': system,
            'messages': [
              {'role': 'user', 'content': user},
            ],
          },
        );
        if (code != 200) throw _httpError(prov, code, text);
        final d = jsonDecode(text);
        final parts = (d['content'] as List? ?? []);
        return parts.whereType<Map>().map((p) => (p['text'] ?? '').toString()).join();
      }
      var base = (prov['base_url'] ?? '').toString().trim();
      if (base.isEmpty) base = (cfg['custom_base_url'] ?? '').toString().trim();
      if (base.isEmpty) throw LlmException('请先在「设置」里填写接口地址（Base URL）');
      final headers = <String, String>{};
      if (key.isNotEmpty) headers['authorization'] = 'Bearer $key';
      final (code, text) = await post('${_trimSlash(base)}/chat/completions', headers, {
        'model': model,
        'stream': false,
        'messages': [
          {'role': 'system', 'content': system},
          {'role': 'user', 'content': user},
        ],
      });
      if (code != 200) throw _httpError(prov, code, text);
      try {
        final d = jsonDecode(text);
        return (d['choices'][0]['message']['content'] ?? '').toString();
      } catch (_) {
        return '';
      }
    } on LlmException {
      rethrow;
    } on SocketException catch (e) {
      throw LlmException('网络连接失败：${e.message}');
    } on HandshakeException catch (e) {
      throw LlmException('网络安全连接失败：${e.message}');
    } on TimeoutException {
      throw LlmException('请求超时，请检查网络后重试');
    } finally {
      client.close(force: true);
    }
  }

  // ---------- 业务封装 ----------
  static Future<String> translate(AppState st, String text, String langId) async {
    final key = '$langId|$text';
    final cached = st.transCache[key];
    if (cached != null) return cached;
    final out = (await complete(st, translateSystemPrompt(), translateUserPrompt(text, langId))).trim();
    if (out.isEmpty) throw LlmException('翻译没有返回内容');
    st.transCache[key] = out;
    return out;
  }

  static Future<Map<String, dynamic>> generateScenario(AppState st, String idea) async {
    final raw = await complete(st, scenarioGenSystem(st), '场景想法：${idea.trim()}');
    final data = parseJsonLoose(raw);
    if (data == null) throw LlmException('AI 返回格式不对，请再试一次，或直接手动填写');
    String s(dynamic v) => (v ?? '').toString().trim();
    return {
      'name': s(data['name']),
      'en': s(data['en']),
      'icon': s(data['icon']).isEmpty ? '💬' : s(data['icon']),
      'desc': s(data['desc']),
      'opener': s(data['opener']),
      'role': s(data['role']),
    };
  }

  static Future<Map<String, dynamic>> evaluate(AppState st) async {
    final userCount = st.msgs.where((m) => m['role'] == 'user').length;
    if (userCount == 0) throw LlmException('先和老师聊几句，再来评分吧');
    final p = buildEvalPrompt(st, st.msgs);
    final lv = K.level(st.cfg['level'].toString());
    var raw = await complete(st, p.system, p.user, maxTokens: 2000);
    var data = parseJsonLoose(raw);
    if (data == null) {
      raw = await complete(st,
          '${p.system}\nIMPORTANT: your previous answer was not valid JSON. Reply with ONLY the JSON object.', p.user,
          maxTokens: 2000);
      data = parseJsonLoose(raw);
    }
    if (data == null) throw LlmException('评估结果解析失败，请重试');
    return normalizeEval(data, (lv['code'] ?? '').toString(), userCount);
  }

  /// 自定义语言（内置静态翻译没有的语言）：让 AI 把内置情景的「名称 + 开场白」翻译成该语言并缓存。
  /// 失败静默（界面回退英文），下次进入再试。
  static Future<void> ensureScenarioI18n(AppState st) async {
    if (!st.aiNeedsScenarioI18n) return;
    final langId = st.aiLang;
    final lang = K.lang(langId);
    final target = '${lang['native']} (${lang['en_name'] ?? lang['name']})';
    final defs = <String, Map<String, String>>{};
    for (final s in K.scenarios) {
      defs[s['id'].toString()] = {
        'name': (s['en'] ?? '').toString(),
        'opener': (s['opener'] ?? '').toString(),
      };
    }
    final sys = 'You translate UI strings for a speaking-practice app. Translate the English scenario names and opening lines into $target. '
        'For each scenario id return {"name": short natural name (1-3 words) a native speaker would see in an app menu, '
        '"opener": a natural first sentence a learner could say in that situation in $target}. '
        'Return ONLY a valid JSON object like {"0":{"name":"...","opener":"..."}, ...} with no extra text.';
    try {
      var raw = await complete(st, sys, jsonEncode(defs), maxTokens: 2500);
      var data = parseJsonLoose(raw);
      if (data == null) {
        raw = await complete(st, '$sys\nIMPORTANT: reply with ONLY valid JSON.', jsonEncode(defs), maxTokens: 2500);
        data = parseJsonLoose(raw);
      }
      if (data == null) return;
      if (st.aiLang != langId) return; // 等待期间用户又切换了语言，放弃本次结果
      final out = <String, dynamic>{};
      for (final e in data.entries) {
        if (e.value is Map) {
          final m = e.value as Map;
          final n = (m['name'] ?? '').toString().trim();
          final o = (m['opener'] ?? '').toString().trim();
          if (n.isNotEmpty || o.isNotEmpty) out[e.key.toString()] = {'name': n, 'opener': o};
        }
      }
      if (out.isNotEmpty) await st.putScenarioI18n(langId, out);
    } catch (_) {}
  }
}
