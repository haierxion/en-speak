import 'dart:convert';

import '../core.dart';

/// 回复拆分结果
class ReplyParts {
  final String fix;
  final String note;
  final String body;
  const ReplyParts(this.fix, this.note, this.body);
  bool get isEmpty => fix.isEmpty && note.isEmpty && body.isEmpty;
}

final RegExp _cjkRe = RegExp(r'[\u4e00-\u9fff]');
final RegExp _noteRe = RegExp(r'^(?:note|备注|注意|注|註)\s*[:：]', caseSensitive: false);
final RegExp _fixRe = RegExp(r'^fix\s*[:：]\s*', caseSensitive: false);

String _nativeEnName(String langId) => (K.lang(langId)['en_name'] ?? K.lang(langId)['native'] ?? 'English').toString();

/// 系统提示词（与桌面版 _system_prompt 一致：角色 → 规则 → 纠错规则 → 风格 → 难度）
String buildSystemPrompt(AppState st, Map<String, dynamic> sc) {
  final cfg = st.cfg;
  final ai = K.lang(st.aiLang);
  final user = K.lang(st.userLang);
  final nativeEn = _nativeEnName(st.nativeLang);
  String role;
  if (sc['id'] == '0' || sc['voice_only'] == true) {
    role = K.freeRole.replaceAll('{lang}', ai['native'].toString()).replaceAll('{native}', nativeEn);
  } else {
    role = '${sc['role']} Stay in character as this role.';
  }
  var rules = 'Always answer in ${ai['native']} (${ai['name']}) in every reply; '
      'the whole conversation is in ${ai['native']}.';
  if (user['id'] != ai['id']) {
    rules += " This is a bilingual practice: the learner talks to you in ${user['native']} (${user['name']}) "
        "and wants to see how it is said in ${ai['native']} (${ai['name']}). Always reply in ${ai['native']}; "
        "do NOT ask the learner to speak ${ai['native']} and do NOT comment on which language they used — just respond naturally to what they said. "
        "In the 'Fix:' line (only if the learner's own sentence has a mistake) correct their ${user['native']} sentence; "
        "do not translate it there — any ${ai['native']} wording goes in your reply.";
  }
  String styleLine;
  if (cfg['style'] == 'custom') {
    final cs = Map<String, dynamic>.from(cfg['custom_style'] as Map? ?? {});
    final p = (cs['prompt'] ?? '').toString().trim();
    final n = (cs['name'] ?? '').toString().trim();
    styleLine = 'Speaking style — ${n.isNotEmpty ? '($n) ' : ''}${p.isNotEmpty ? p : K.styles[0]['prompt']}';
  } else {
    final stl = K.style(cfg['style'].toString());
    styleLine = 'Speaking style — ${stl['prompt']}';
  }
  final lv = K.level(cfg['level'].toString());
  final levelLine = (lv['prompt'] ?? '').toString().isNotEmpty ? '\n\nDifficulty level — ${lv['prompt']}' : '';
  final corr = K.correctionRules.replaceAll('{native}', nativeEn);
  return '$role\n\n$rules\n\n$corr\n\n$styleLine$levelLine';
}

/// 解析老师回复：Fix 行 / Note 行 / 正文（目标语为 CJK 时，汉字行不算 Note）
ReplyParts parseReply(String text, {required bool cjkTarget}) {
  final lines = text
      .split(RegExp(r'\n+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  var fix = '';
  var note = '';
  final reply = <String>[];
  for (final ln in lines) {
    if (RegExp(r'^fix\s*[:：]', caseSensitive: false).hasMatch(ln)) {
      fix = ln.replaceFirst(_fixRe, '');
    } else if (RegExp(r'^note\s*[:：]', caseSensitive: false).hasMatch(ln)) {
      note += '${note.isEmpty ? '' : ' '}${ln.replaceFirst(RegExp(r'^note\s*[:：]\s*', caseSensitive: false), '')}';
    } else if (!cjkTarget && _cjkRe.hasMatch(ln)) {
      note += '${note.isEmpty ? '' : ' '}$ln';
    } else {
      reply.add(ln);
    }
  }
  return ReplyParts(fix, note, reply.join(' '));
}

/// 按句切分（。！？ / .!? 后跟空白或结尾）
List<String> splitSentences(String text) {
  final t = text.trim();
  if (t.isEmpty) return [];
  final out = <String>[];
  final buf = StringBuffer();
  for (int i = 0; i < t.length; i++) {
    final ch = t[i];
    buf.write(ch);
    var end = '。！？؟'.contains(ch);
    if (!end && '.!?'.contains(ch)) {
      final next = i + 1 < t.length ? t[i + 1] : '';
      if (next.isEmpty || RegExp(r'\s').hasMatch(next)) end = true;
    }
    if (end) {
      final s = buf.toString().trim();
      if (s.isNotEmpty) out.add(s);
      buf.clear();
    }
  }
  final rest = buf.toString().trim();
  if (rest.isNotEmpty) out.add(rest);
  return out;
}

/// 朗读前清洗（与桌面 tts_clean 一致）：去 markdown、Fix→目标语“更正”、跳过 Note/解释句
String ttsClean(String text, String langId) {
  final meta = K.lang(langId);
  final cjk = meta['cjk'] == true;
  var t = text.replaceAll(RegExp(r'[*_`#>]'), '');
  t = t.replaceAll(RegExp(r'^\s*[-*]\s+', multiLine: true), '');
  t = t.replaceAllMapped(RegExp(r'\bFix\s*[:：]\s*', caseSensitive: false), (_) => '${meta['fix_tts']} ');
  final kept = <String>[];
  for (final part in splitSentences(t)) {
    if (_noteRe.hasMatch(part)) continue;
    if (!cjk && _cjkRe.hasMatch(part)) continue;
    kept.add(part);
  }
  return kept.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// 宽松解析 LLM 返回的 JSON（容忍代码块、前后废话、字符串内未转义换行、尾逗号）
Map<String, dynamic>? parseJsonLoose(String? raw) {
  if (raw == null) return null;
  var t = raw.trim();
  t = t.replaceAll(RegExp(r'^```(?:json)?\s*', multiLine: true), '').replaceAll(RegExp(r'\s*```$'), '').trim();
  final a = t.indexOf('{');
  final b = t.lastIndexOf('}');
  if (a < 0 || b <= a) return null;
  t = t.substring(a, b + 1);
  Map<String, dynamic>? tryDecode(String s) {
    try {
      final v = jsonDecode(s);
      return v is Map ? Map<String, dynamic>.from(v) : null;
    } catch (_) {
      return null;
    }
  }

  final first = tryDecode(t);
  if (first != null) return first;
  // 修正字符串内未转义的换行/制表符
  final out = StringBuffer();
  var inStr = false;
  var esc = false;
  for (final ch in t.split('')) {
    if (inStr) {
      if (esc) {
        out.write(ch);
        esc = false;
      } else if (ch == '\\') {
        out.write(ch);
        esc = true;
      } else if (ch == '"') {
        out.write(ch);
        inStr = false;
      } else if (ch == '\n') {
        out.write('\\n');
      } else if (ch == '\r') {
        // skip
      } else if (ch == '\t') {
        out.write('\\t');
      } else {
        out.write(ch);
      }
    } else {
      if (ch == '"') inStr = true;
      out.write(ch);
    }
  }
  final fixed = out.toString().replaceAll(RegExp(r',\s*([}\]])'), r'$1');
  return tryDecode(fixed);
}

/// 翻译提示词
String translateSystemPrompt() =>
    "You are a translation engine. Translate the given text into the target language, naturally and faithfully. "
    "Preserve line breaks. If a line starts with 'Fix:' keep the 'Fix:' prefix in the translation; "
    "if a line starts with 'Note:' (the explanation in the learner's native language) keep that line unchanged. "
    "Reply with ONLY the translation — no quotes, no notes, no markdown.";
String translateUserPrompt(String text, String langId) =>
    "Target language: ${K.lang(langId)['native']} (${K.lang(langId)['name']})\nText:\n$text";

/// 生成自定义情景的提示词（与桌面 generate_scenario 一致）
String scenarioGenSystem(AppState st) {
  final lang = K.lang(st.userLang);
  return "You design role-play scenarios for a ${lang['native']} speaking-practice app for Chinese learners. "
      "The scenario is played between an AI tutor and the learner. "
      "Given the learner's idea, reply with ONLY a JSON object (no markdown fences, no extra text) with these keys:\n"
      '{"name": "中文短名，2-8个字", "en": "Short English name (2-4 words)", "icon": "一个最贴切的 emoji", '
      '"desc": "中文一句话介绍：你扮演谁、老师扮演谁、练习什么（20-45字）", '
      '"opener": "The learner\'s natural opening line IN ${lang['native']} (one short sentence)", '
      '"role": "English role-play prompt for the AI tutor: who it plays, what to ask or talk about, 2-3 sentences. '
      'Example: You are a friendly barista at a coffee shop. The learner is a customer ordering a drink. Ask about size, hot or iced, milk, and take the order naturally."}';
}

/// 口语评估：提示词 + 结果规范化（与桌面 evaluate_conversation 一致）
class EvalPrompt {
  final String system;
  final String user;
  EvalPrompt(this.system, this.user);
}

EvalPrompt buildEvalPrompt(AppState st, List<Map<String, dynamic>> history) {
  final ai = K.lang(st.aiLang);
  final user = K.lang(st.userLang);
  final native = K.lang(st.nativeLang);
  final nativeEn = _nativeEnName(st.nativeLang);
  final lv = K.level(st.cfg['level'].toString());
  final target = (lv['code'] ?? '').toString().isNotEmpty
      ? 'The learner has set their target level to CEFR ${lv['code']} (${lv['en']}); judge whether their performance meets, exceeds or falls below that level.'
      : 'The learner has not set a target level; estimate their CEFR level from this conversation.';
  final lines = <String>[];
  final start = history.length > 60 ? history.length - 60 : 0;
  for (final m in history.sublist(start)) {
    final role = m['role'] == 'user' ? 'Learner' : 'Tutor';
    var content = (m['content'] ?? '').toString().trim();
    if (m['role'] != 'user') {
      content = content.split('\n').where((x) => !_noteRe.hasMatch(x.trim())).join('\n');
    }
    if (content.isNotEmpty) lines.add('$role: $content');
  }
  var transcript = lines.join('\n');
  if (transcript.length > 8000) transcript = transcript.substring(transcript.length - 8000);
  final sysP = 'You are an experienced oral language examiner using the CEFR (Common European Framework of Reference for Languages, '
      'A1-A2 Basic, B1-B2 Independent, C1-C2 Proficient). '
      "Evaluate the learner's speaking performance in the conversation below. "
      'The language being practised is ${ai['native']} (${ai['name']}). '
      "The learner's own language is ${user['native']} (${user['name']}). $target "
      "If the learner's utterances are in ${ai['native']}, judge that language directly "
      '(range, accuracy, fluency, naturalness, interaction). '
      'If the learner is practising bilingually and speaks ${user['native']}, evaluate how clearly they express ideas '
      'and how well they use any ${ai['native']} they attempt; base the CEFR level mainly on their ${ai['native']} ability. '
      'Write summary, strengths, improvements and advice in ${native['native']} (${nativeEn}), the learner\'s native language; '
      'keep example sentences/excerpts in the language they appear in. '
      'Return ONLY a valid JSON object (no markdown fences, no extra text) with exactly this schema:\n'
      '{"cefr":"B1","overall":72,"scores":{"grammar":70,"vocabulary":68,"fluency":74,"naturalness":66,"interaction":80},'
      '"summary":"2-3 sentences overall evaluation","strengths":["...","..."],"improvements":["...","..."],"advice":["...","..."]}\n'
      "cefr: one of A1, A2, B1, B2, C1, C2 - the learner's current estimated level (or whether they meet the target level). "
      'overall: integer 0-100. scores: integers 0-100 for grammar, vocabulary, fluency, naturalness, interaction. '
      'strengths: 2-4 short points; improvements: 2-4 concrete points quoting examples from the conversation; advice: 1-3 next steps.';
  return EvalPrompt(sysP, 'Conversation transcript:\n$transcript');
}

Map<String, dynamic> normalizeEval(Map<String, dynamic> data, String targetLevel, int msgCount) {
  int i100(dynamic v) {
    int n;
    if (v is num) {
      n = v.round();
    } else {
      n = int.tryParse('${v ?? ''}') ?? 0;
    }
    return n.clamp(0, 100);
  }

  List<String> strlist(dynamic v, {int limit = 6, int maxLen = 240}) {
    List items;
    if (v is List) {
      items = v;
    } else if (v is String && v.trim().isNotEmpty) {
      items = [v];
    } else {
      items = [];
    }
    final out = <String>[];
    for (final x in items) {
      String s;
      if (x is Map) {
        s = (x['text'] ?? x['point'] ?? '').toString();
      } else {
        s = (x ?? '').toString();
      }
      s = s.trim();
      if (s.isEmpty) continue;
      out.add(s.length > maxLen ? s.substring(0, maxLen) : s);
      if (out.length >= limit) break;
    }
    return out;
  }

  final rawScores = data['scores'] is Map ? Map<String, dynamic>.from(data['scores'] as Map) : <String, dynamic>{};
  final scores = <String, int>{
    'grammar': i100(rawScores['grammar']),
    'vocabulary': i100(rawScores['vocabulary']),
    'fluency': i100(rawScores['fluency']),
    'naturalness': i100(rawScores['naturalness']),
    'interaction': i100(rawScores['interaction']),
  };
  var overall = i100(data['overall']);
  if (overall == 0 && scores.values.any((v) => v > 0)) {
    overall = (scores.values.reduce((a, b) => a + b) / scores.length).round();
  }
  var cefr = (data['cefr'] ?? '').toString().trim().toUpperCase();
  if (cefr.length > 2) cefr = cefr.substring(0, 2);
  const valid = {'A1', 'A2', 'B1', 'B2', 'C1', 'C2'};
  if (!valid.contains(cefr)) {
    cefr = overall >= 90 ? 'C2' : overall >= 80 ? 'C1' : overall >= 70 ? 'B2' : overall >= 60 ? 'B1' : overall >= 45 ? 'A2' : 'A1';
  }
  return {
    'cefr': cefr,
    'overall': overall,
    'scores': scores,
    'summary': (data['summary'] ?? '').toString().trim(),
    'strengths': strlist(data['strengths']),
    'improvements': strlist(data['improvements']),
    'advice': strlist(data['advice']),
    'target_level': targetLevel,
    'messages': msgCount,
  };
}
