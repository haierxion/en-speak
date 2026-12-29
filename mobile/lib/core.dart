import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

/// 常量库：从 assets/data/constants.json 加载（由桌面版 app.py 导出，字段完全一致）
class K {
  static Map<String, dynamic> data = {};
  static List<Map<String, dynamic>> scenarios = [];
  static List<Map<String, dynamic>> langs = [];
  static List<Map<String, dynamic>> styles = [];
  static List<Map<String, dynamic>> levels = [];
  static List<Map<String, dynamic>> providers = [];
  static List<Map<String, dynamic>> whisperSizes = [];
  static Map<String, String> scenarioDescEn = {};
  static String freeRole = '';
  static String correctionRules = '';

  static Future<void> load() async {
    final s = await rootBundle.loadString('assets/data/constants.json');
    data = jsonDecode(s) as Map<String, dynamic>;
    scenarios = List<Map<String, dynamic>>.from(data['scenarios']);
    langs = List<Map<String, dynamic>>.from(data['langs']);
    styles = List<Map<String, dynamic>>.from(data['styles']);
    levels = List<Map<String, dynamic>>.from(data['levels']);
    providers = List<Map<String, dynamic>>.from(data['providers']);
    whisperSizes = List<Map<String, dynamic>>.from(data['whisper_sizes']);
    scenarioDescEn = Map<String, String>.from(data['scenarioDescEn'] ?? {});
    freeRole = data['freeRole'] ?? '';
    correctionRules = data['correctionRules'] ?? '';
  }

  static Map<String, dynamic> lang(String id) =>
      langs.firstWhere((l) => l['id'] == id, orElse: () => langs.first);
  static Map<String, dynamic> scenario(String id) =>
      scenarios.firstWhere((s) => s['id'] == id, orElse: () => scenarios.first);
  static Map<String, dynamic> style(String id) =>
      styles.firstWhere((s) => s['id'] == id, orElse: () => styles.first);
  static Map<String, dynamic> level(String id) =>
      levels.firstWhere((l) => l['id'] == id, orElse: () => levels.first);
  static Map<String, dynamic> provider(String id) =>
      providers.firstWhere((p) => p['id'] == id, orElse: () => providers.first);
  static List<Map<String, dynamic>> voicesOf(String langId) =>
      List<Map<String, dynamic>>.from(lang(langId)['voices'] as List);

  /// 手机版精简语言：我的语言只留「中文 + 英语」（AI 回答固定英语，见 _sanitize）
  static List<Map<String, dynamic>> get userLangs =>
      langs.where((l) => l['id'] == 'en' || l['id'] == 'zh').toList();

  /// 某风格在某 AI 语言下的推荐音色（与桌面版 _recommended_voice 一致）
  static String recommendedVoice(String styleId, String langId) {
    final lang = K.lang(langId);
    final st = styles.where((s) => s['id'] == styleId).toList();
    if (st.isNotEmpty) {
      for (final kw in (st.first['kw'] as List? ?? [])) {
        for (final v in (lang['voices'] as List)) {
          if ((v['tag'] ?? '').toString().contains(kw.toString())) {
            return v['id'].toString();
          }
        }
      }
    }
    return lang['default_voice'].toString();
  }
}

const List<String> kScenarioTints = [
  'rgba(99,102,241,.14)', 'rgba(245,158,11,.16)', 'rgba(239,68,68,.13)',
  'rgba(14,165,233,.14)', 'rgba(139,92,246,.15)', 'rgba(16,185,129,.14)',
  'rgba(236,72,153,.13)', 'rgba(217,70,239,.13)', 'rgba(20,184,166,.14)',
  'rgba(59,130,246,.14)',
];

Map<String, dynamic> defaultCfg() => {
      'provider': 'deepseek',
      'api_keys': <String, dynamic>{},
      'provider_models': <String, dynamic>{},
      'custom_base_url': '',
      'ollama_url': 'http://127.0.0.1:11434',
      'ollama_model': 'qwen2.5:3b',
      'whisper_size': 'base',
      'voice': 'en-US-AriaNeural',
      'voice_by_lang': <String, dynamic>{},
      'rate': 15,
      'sentence_gap': 0.10,
      'autoplay': true,
      'theme': 'light',
      'language': 'en',
      'user_lang': 'en',
      'native_lang': 'zh',
      'style': 'casual',
      'custom_style': {'name': '', 'prompt': ''},
      'level': 'auto',
      'ui_lang': 'zh',
      'custom_scenarios': <dynamic>[],
    };

/// 会话管理器（对应桌面 app.py 的 App：配置、历史、语言/风格/难度切换）
class AppState extends ChangeNotifier {
  Map<String, dynamic> cfg = {};
  Map<String, List<Map<String, dynamic>>> histories = {};
  String scenario = '0';
  late Directory docs;
  bool ready = false;
  final Map<String, String> transCache = {};

  // ---------- 路径 ----------
  String get appDir => '${docs.path}/en_speak';
  File get _cfgFile => File('$appDir/config.json');
  File get _histFile => File('$appDir/chat_history.json');
  String get tmpDir => '${docs.path}/en_speak/tmp';

  // ---------- 初始化 / 持久化 ----------
  Future<void> init() async {
    await K.load();
    docs = await getApplicationDocumentsDirectory();
    await Directory(appDir).create(recursive: true);
    await Directory(tmpDir).create(recursive: true);
    cfg = defaultCfg();
    if (await _cfgFile.exists()) {
      try {
        final d = jsonDecode(await _cfgFile.readAsString());
        if (d is Map) {
          for (final k in cfg.keys) {
            if (d.containsKey(k)) cfg[k] = d[k];
          }
          if (d['scenario'] != null) cfg['scenario'] = d['scenario'];
        }
      } catch (_) {}
    }
    _sanitize();
    try {
      if (await _histFile.exists()) {
        final d = jsonDecode(await _histFile.readAsString());
        if (d is Map) {
          histories = {};
          for (final e in d.entries) {
            histories[e.key.toString()] = (e.value as List)
                .map((m) => Map<String, dynamic>.from(m as Map))
                .toList();
          }
        }
      }
    } catch (_) {}
    final sc = (cfg['scenario'] ?? '0').toString();
    scenario = findScenario(sc) != null ? sc : '0';
    ready = true;
    notifyListeners();
  }

  void _sanitize() {
    Map<String, dynamic> m(String key) =>
        cfg[key] is Map ? Map<String, dynamic>.from(cfg[key] as Map) : <String, dynamic>{};
    cfg['api_keys'] = m('api_keys');
    cfg['provider_models'] = m('provider_models');
    cfg['voice_by_lang'] = m('voice_by_lang');
    final cs = m('custom_style');
    cs['name'] = (cs['name'] ?? '').toString().trim();
    cs['prompt'] = (cs['prompt'] ?? '').toString().trim();
    cfg['custom_style'] = cs;
    if (K.providers.every((p) => p['id'] != cfg['provider'])) cfg['provider'] = 'deepseek';
    cfg['language'] = 'en'; // AI 回答语言固定英语
    if (cfg['user_lang'] != 'en' && cfg['user_lang'] != 'zh') cfg['user_lang'] = 'en'; // 我的语言只留中文/英语
    if (cfg['native_lang'] != 'zh' && cfg['native_lang'] != 'en') cfg['native_lang'] = 'zh'; // 母语只留中文/英文
    if (K.styles.every((s) => s['id'] != cfg['style']) && cfg['style'] != 'custom') cfg['style'] = 'casual';
    if (cfg['style'] == 'custom' && (cs['prompt'] as String).isEmpty) cfg['style'] = 'casual';
    if (K.levels.every((l) => l['id'] != cfg['level'])) cfg['level'] = 'auto';
    final r = int.tryParse('${cfg['rate']}');
    cfg['rate'] = r == null ? 15 : r.clamp(-20, 30);
    final g = double.tryParse('${cfg['sentence_gap']}');
    cfg['sentence_gap'] = g == null ? 0.10 : double.parse(g.clamp(0.05, 0.6).toStringAsFixed(2));
    final voices = K.voicesOf(cfg['language']);
    if (voices.every((v) => v['id'] != cfg['voice'])) {
      final saved = cfg['voice_by_lang'][cfg['language']];
      cfg['voice'] = voices.any((v) => v['id'] == saved)
          ? saved
          : K.recommendedVoice(cfg['style'], cfg['language']);
    }
    cfg['voice_by_lang'][cfg['language']] = cfg['voice'];
    cfg['custom_scenarios'] = (cfg['custom_scenarios'] is List)
        ? List<Map<String, dynamic>>.from((cfg['custom_scenarios'] as List).map((e) => Map<String, dynamic>.from(e as Map)))
        : <Map<String, dynamic>>[];
    if (cfg['theme'] != 'dark') cfg['theme'] = 'light';
    if (cfg['ui_lang'] != 'en') cfg['ui_lang'] = 'zh';
  }

  Future<void> saveConfig() async {
    cfg['scenario'] = scenario;
    await _cfgFile.writeAsString(jsonEncode(cfg));
  }

  Future<void> saveHistory() async {
    final m = msgs;
    if (m.length > 200) m.removeRange(0, m.length - 200);
    histories[histKey] = m;
    await _histFile.writeAsString(jsonEncode(histories));
  }

  // ---------- 语言/文案辅助 ----------
  String get userLang => (cfg['user_lang'] ?? 'en').toString();
  String get aiLang => (cfg['language'] ?? 'en').toString();
  String get nativeLang => (cfg['native_lang'] ?? 'zh').toString();
  String get uiLang => cfg['ui_lang'] == 'en' ? 'en' : 'zh';
  bool get isEn => uiLang == 'en';
  String tr(String zh, String en) => isEn ? en : zh;
  String langName(String id) {
    final l = K.lang(id);
    return isEn ? (l['en_name'] ?? l['name'] ?? id).toString() : (l['name'] ?? id).toString();
  }

  String langLabel(String id) {
    final l = K.lang(id);
    return isEn ? (l['en_name'] ?? l['name']).toString() : '${l['name']} · ${l['native']}';
  }

  String langSay(String id) {
    final l = K.lang(id);
    return isEn ? (l['en_name'] ?? 'English').toString() : (l['say'] ?? '英语').toString();
  }

  String voiceTag(Map v) => isEn ? (v['tag_en'] ?? v['tag'] ?? '').toString() : (v['tag'] ?? '').toString();
  String styleLabel(Map s) => isEn ? (s['en'] ?? s['name']).toString() : (s['name'] ?? '').toString();
  String levelLabel(Map l) => isEn ? (l['en'] ?? l['name']).toString() : (l['name'] ?? '').toString();
  String providerName(Map p) => isEn ? (p['name_en'] ?? p['name']).toString() : (p['name'] ?? '').toString();
  String providerSub(Map p) => isEn ? (p['sub_en'] ?? p['sub'] ?? '').toString() : (p['sub'] ?? '').toString();
  String providerNote(Map p) => isEn ? (p['note_en'] ?? p['note'] ?? '').toString() : (p['note'] ?? '').toString();

  // ---------- 情景 ----------
  List<Map<String, dynamic>> get customScenarios =>
      List<Map<String, dynamic>>.from(cfg['custom_scenarios'] as List);
  List<Map<String, dynamic>> get allScenarios => [...K.scenarios, ...customScenarios];

  Map<String, dynamic>? findScenario(String? id) {
    for (final s in allScenarios) {
      if (s['id'] == id) return s;
    }
    return null;
  }

  Map<String, dynamic> get currentScenario => findScenario(scenario) ?? K.scenarios[0];
  bool isCustomScenario(Map sc) => customScenarios.any((c) => c['id'] == sc['id']);

  String scName(Map sc) {
    if (isEn) {
      if (isCustomScenario(sc)) return (sc['en'] ?? '').toString().isNotEmpty ? sc['en'].toString() : (sc['name'] ?? '').toString();
      return (sc['en'] ?? sc['name'] ?? '').toString();
    }
    if (isCustomScenario(sc)) return (sc['name'] ?? '').toString();
    final n = (sc['name'] ?? '').toString();
    return n;
  }

  String scSub(Map sc) => isEn ? '' : (isCustomScenario(sc) ? (sc['en'] ?? '').toString() : (sc['en'] ?? '').toString());
  String scDesc(Map sc) => isEn ? (sc['desc_en'] ?? sc['desc'] ?? '').toString() : (sc['desc'] ?? '').toString();
  String scRole(Map sc) => (sc['role'] ?? '').toString();
  String scIcon(Map sc) => (sc['icon'] ?? '💬').toString();
  String scOpener(Map sc) => (sc['opener'] ?? '').toString();

  Future<void> selectScenario(String id) async {
    if (findScenario(id) == null) return;
    scenario = id;
    await saveConfig();
    notifyListeners();
  }

  Future<String> saveCustomScenario(Map<String, dynamic> data, {String? editId}) async {
    final list = customScenarios;
    if (editId != null) {
      final i = list.indexWhere((c) => c['id'] == editId);
      if (i >= 0) {
        final old = list[i];
        list[i] = {...old, ...data};
        cfg['custom_scenarios'] = list;
        await saveConfig();
        notifyListeners();
        return editId;
      }
    }
    final id = 'c${DateTime.now().millisecondsSinceEpoch}';
    final sc = <String, dynamic>{
      'id': id,
      'name': (data['name'] ?? '').toString().trim().isEmpty ? '自定义情景' : (data['name'] ?? '').toString().trim(),
      'en': (data['en'] ?? '').toString().trim().isEmpty ? 'Custom' : (data['en'] ?? '').toString().trim(),
      'icon': (data['icon'] ?? '').toString().trim().isEmpty ? '💬' : (data['icon'] ?? '').toString().trim(),
      'desc': (data['desc'] ?? '').toString().trim(),
      'desc_en': (data['desc'] ?? '').toString().trim(),
      'opener': (data['opener'] ?? '').toString().trim(),
      'role': (data['role'] ?? '').toString().trim(),
      'tint': kScenarioTints[list.length % kScenarioTints.length],
    };
    list.add(sc);
    cfg['custom_scenarios'] = list;
    await saveConfig();
    notifyListeners();
    return id;
  }

  Future<void> deleteCustomScenario(String id) async {
    final list = customScenarios..removeWhere((c) => c['id'] == id);
    cfg['custom_scenarios'] = list;
    if (scenario == id) scenario = '0';
    await saveConfig();
    notifyListeners();
  }

  // ---------- 对话历史 ----------
  String get histKey => '$userLang>$aiLang:$scenario';
  List<Map<String, dynamic>> get msgs => histories.putIfAbsent(histKey, () => <Map<String, dynamic>>[]);

  Future<void> addUserMessage(String text) async {
    msgs.add({'role': 'user', 'content': text});
    await saveHistory();
    notifyListeners();
  }

  Future<void> clearChat() async {
    msgs.clear();
    await saveHistory();
    notifyListeners();
  }

  // ---------- 语言 / 风格 / 难度 ----------
  Future<void> setLanguages(String user, String ai) async {
    final oldAi = aiLang;
    final oldVoice = cfg['voice']?.toString();
    cfg['user_lang'] = user;
    cfg['language'] = ai;
    final valid = K.voicesOf(ai).map((v) => v['id']).toSet();
    if (ai != oldAi || !valid.contains(oldVoice)) {
      final saved = cfg['voice_by_lang'][ai];
      cfg['voice'] = valid.contains(saved)
          ? saved
          : K.recommendedVoice(cfg['style'].toString(), ai);
      cfg['voice_by_lang'][ai] = cfg['voice'];
    }
    _sanitize();
    await saveConfig();
    notifyListeners();
  }

  Future<void> setStyle(String sid) async {
    if (sid == 'custom') {
      final cs = Map<String, dynamic>.from(cfg['custom_style'] as Map);
      if ((cs['prompt'] ?? '').toString().trim().isEmpty) return;
      cfg['style'] = 'custom';
      await saveConfig();
      notifyListeners();
      return;
    }
    if (K.styles.every((s) => s['id'] != sid)) return;
    cfg['style'] = sid;
    final rec = K.recommendedVoice(sid, aiLang);
    cfg['voice'] = rec;
    cfg['voice_by_lang'][aiLang] = rec;
    await saveConfig();
    notifyListeners();
  }

  Future<void> setCustomStyle(String name, String prompt) async {
    cfg['custom_style'] = {'name': name.trim(), 'prompt': prompt.trim()};
    cfg['style'] = 'custom';
    await saveConfig();
    notifyListeners();
  }

  Future<void> setLevel(String lid) async {
    if (K.levels.every((l) => l['id'] != lid)) return;
    cfg['level'] = lid;
    await saveConfig();
    notifyListeners();
  }

  Future<void> setVoice(String vid) async {
    cfg['voice'] = vid;
    cfg['voice_by_lang'][aiLang] = vid;
    await saveConfig();
    notifyListeners();
  }

  Future<void> setValue(String key, dynamic value) async {
    cfg[key] = value;
    _sanitize();
    await saveConfig();
    notifyListeners();
  }

  Future<void> setProvider(String id) async {
    cfg['provider'] = id;
    await saveConfig();
    notifyListeners();
  }

  Future<void> setApiKey(String pid, String key) async {
    final m = Map<String, dynamic>.from(cfg['api_keys'] as Map);
    m[pid] = key.trim();
    cfg['api_keys'] = m;
    await saveConfig();
    notifyListeners();
  }

  Future<void> setProviderModel(String pid, String model) async {
    final m = Map<String, dynamic>.from(cfg['provider_models'] as Map);
    m[pid] = model.trim();
    cfg['provider_models'] = m;
    await saveConfig();
    notifyListeners();
  }
}
