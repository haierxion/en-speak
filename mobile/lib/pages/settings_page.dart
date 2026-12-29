import 'dart:async';

import 'package:flutter/material.dart';

import '../core.dart';
import '../globals.dart';
import '../services/asr.dart';
import '../widgets/common.dart';
import 'custom_lang_page.dart';
import 'tts_diag_page.dart';

/// ⚙️ 设置页（对应桌面设置弹窗：对话引擎 / 纠错解释·母语 / 老师的声音 / 语音识别 / 外观 / 关于）
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final TextEditingController _keyCtrl = TextEditingController();
  final TextEditingController _modelCtrl = TextEditingController();
  final TextEditingController _customBaseCtrl = TextEditingController();
  final TextEditingController _ollamaUrlCtrl = TextEditingController();
  final TextEditingController _ollamaModelCtrl = TextEditingController();
  Timer? _saveTimer;
  bool _showKey = false;
  final Map<String, double> _dlProgress = {};
  String? _downloading;

  AppState get st => gState;

  @override
  void initState() {
    super.initState();
    _syncProviderFields();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    for (final c in [_keyCtrl, _modelCtrl, _customBaseCtrl, _ollamaUrlCtrl, _ollamaModelCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncProviderFields() {
    final p = K.provider(st.cfg['provider'].toString());
    _keyCtrl.text = (st.cfg['api_keys'][p['id']] ?? '').toString();
    final savedModel = (st.cfg['provider_models'][p['id']] ?? '').toString();
    final models = (p['models'] as List? ?? []);
    _modelCtrl.text = savedModel.isNotEmpty ? savedModel : (models.isEmpty ? '' : models.first.toString());
    _customBaseCtrl.text = (st.cfg['custom_base_url'] ?? '').toString();
    _ollamaUrlCtrl.text = (st.cfg['ollama_url'] ?? 'http://127.0.0.1:11434').toString();
    _ollamaModelCtrl.text = (st.cfg['ollama_model'] ?? 'qwen2.5:3b').toString();
  }

  void _persistSoon() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), () async {
      await st.saveConfig();
    });
  }

  Future<void> _pickProvider(String pid) async {
    await st.setProvider(pid);
    if (!mounted) return;
    setState(() {
      _showKey = false;
      _syncProviderFields();
    });
  }

  String _voiceName(String id) {
    final voices = K.voicesOf(st.aiLang);
    for (final v in voices) {
      if (v['id'] == id) return (v['name'] ?? id).toString();
    }
    return id;
  }

  Future<void> _downloadModel(String size) async {
    if (_downloading != null) return;
    setState(() {
      _downloading = size;
      _dlProgress[size] = 0;
    });
    try {
      await WhisperService.download(st, size, (p, name) {
        if (mounted) setState(() => _dlProgress[size] = p);
      });
      if (!mounted) return;
      showToast(context, st.tr('「$size」语音识别模型下载完成', 'The "$size" speech model is ready'));
      setState(() {});
    } catch (e) {
      if (mounted) showToast(context, '${st.tr('下载失败：', 'Download failed: ')}$e', error: true);
    } finally {
      if (mounted) {
        setState(() {
          _downloading = null;
          _dlProgress.remove(size);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = K.provider(st.cfg['provider'].toString());
    final kind = p['kind'].toString();
    final models = (p['models'] as List? ?? []).map((e) => e.toString()).toList();
    final voices = K.voicesOf(st.aiLang);
    final rate = int.tryParse('${st.cfg['rate']}') ?? 15;
    final gap = double.tryParse('${st.cfg['sentence_gap']}') ?? 0.10;

    InputDecoration dec(String hint) => InputDecoration(
          hintText: hint,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        );

    return Scaffold(
      appBar: AppBar(title: Text('⚙️ ${st.tr('设置', 'Settings')}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 36),
        children: [
          // ---------- 对话引擎 ----------
          SectionTitle(st.tr('对话引擎', 'AI engine')),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(st.tr('选择 AI 服务商（各家的 Key 分开保存）', 'Pick an AI provider (API keys are saved separately)'), style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: p2(p).map((pv) {
                    final pid = pv['id'].toString();
                    final sel = pid == p['id'];
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _pickProvider(pid),
                      child: Container(
                        width: 96,
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                        decoration: BoxDecoration(
                          color: sel ? cs.primaryContainer.withValues(alpha: 0.5) : cs.surfaceContainerHighest.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: sel ? cs.primary : cs.outlineVariant.withValues(alpha: 0.5), width: sel ? 1.5 : 1),
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: _hexColor((pv['icon_bg'] ?? '#6b7280').toString()), borderRadius: BorderRadius.circular(8)),
                              child: Text((pv['icon'] ?? '').toString(), style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w800)),
                            ),
                            const SizedBox(height: 5),
                            Text(st.providerName(pv), style: TextStyle(fontSize: 11.5, fontWeight: sel ? FontWeight.w800 : FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Divider(color: cs.outlineVariant.withValues(alpha: 0.5)),
                const SizedBox(height: 6),
                if (kind == 'ollama') ...[
                  Text(st.tr('Ollama（局域网连电脑上的 Ollama）', 'Ollama (connect to Ollama on your computer over LAN)'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(
                    st.tr('手机上不能直接装 Ollama：这里填电脑的局域网地址（如 http://192.168.1.5:11434）。\n想真正「手机本地离线」跑模型，请等后续版本的「🦙 本地模型（llama.cpp）」；日常推荐用 DeepSeek 等云端 Key，便宜好用。',
                        'Ollama cannot run on a phone: enter your computer\'s LAN address (e.g. http://192.168.1.5:11434).\nOn-device local LLM (llama.cpp) is coming in a later version; DeepSeek and other cloud keys are recommended for now.'),
                    style: TextStyle(fontSize: 12, height: 1.5, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _ollamaUrlCtrl,
                    decoration: dec('http://192.168.1.5:11434'),
                    onChanged: (v) {
                      st.cfg['ollama_url'] = v.trim();
                      _persistSoon();
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _ollamaModelCtrl,
                    decoration: dec('qwen2.5:3b'),
                    onChanged: (v) {
                      st.cfg['ollama_model'] = v.trim();
                      _persistSoon();
                    },
                  ),
                ] else ...[
                  Row(
                    children: [
                      Text(st.providerName(p), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      const SizedBox(width: 6),
                      Expanded(child: Text(st.providerSub(p), style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant), overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                  if (st.providerNote(p).isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(st.providerNote(p), style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.45)),
                  ],
                  const SizedBox(height: 10),
                  if (p['id'] != 'custom') ...[
                    TextField(
                      controller: _keyCtrl,
                      obscureText: !_showKey,
                      decoration: dec(st.tr('粘贴 ${st.providerName(p)} 的 API Key', 'Paste your ${st.providerName(p)} API key')).copyWith(
                        suffixIcon: IconButton(
                          icon: Icon(_showKey ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                          onPressed: () => setState(() => _showKey = !_showKey),
                        ),
                      ),
                      onChanged: (v) {
                        final m = Map<String, dynamic>.from(st.cfg['api_keys'] as Map);
                        m[p['id'].toString()] = v.trim();
                        st.cfg['api_keys'] = m;
                        _persistSoon();
                      },
                    ),
                    if ((p['key_url'] ?? '').toString().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      SelectableText('🔑 ${st.tr('获取 Key：', 'Get a key: ')}${p['key_url']}', style: TextStyle(fontSize: 11.5, color: cs.primary)),
                    ],
                    const SizedBox(height: 10),
                  ] else ...[
                    TextField(
                      controller: _customBaseCtrl,
                      decoration: dec(st.tr('接口地址 Base URL（如 https://api.example.com/v1）', 'Base URL (e.g. https://api.example.com/v1)')),
                      onChanged: (v) {
                        st.cfg['custom_base_url'] = v.trim();
                        _persistSoon();
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _keyCtrl,
                      obscureText: !_showKey,
                      decoration: dec(st.tr('API Key（可留空）', 'API key (optional)')),
                      onChanged: (v) {
                        final m = Map<String, dynamic>.from(st.cfg['api_keys'] as Map);
                        m['custom'] = v.trim();
                        st.cfg['api_keys'] = m;
                        _persistSoon();
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  Text(st.tr('模型', 'Model'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 5),
                  TextField(
                    controller: _modelCtrl,
                    decoration: dec(st.tr('模型名', 'Model name')),
                    onChanged: (v) {
                      final m = Map<String, dynamic>.from(st.cfg['provider_models'] as Map);
                      m[p['id'].toString()] = v.trim();
                      st.cfg['provider_models'] = m;
                      _persistSoon();
                    },
                  ),
                  if (models.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: models.map((m) {
                        final sel = _modelCtrl.text.trim() == m;
                        return ChoiceChip(
                          label: Text(m, style: const TextStyle(fontSize: 11.5)),
                          selected: sel,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) {
                            setState(() => _modelCtrl.text = m);
                            final mm = Map<String, dynamic>.from(st.cfg['provider_models'] as Map);
                            mm[p['id'].toString()] = m;
                            st.cfg['provider_models'] = mm;
                            _persistSoon();
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ],
            ),
          ),

          // ---------- 纠错解释 · 母语 ----------
          SectionTitle(st.tr('纠错解释 · 母语', 'Corrections · Native language')),
          AppCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Text('💡', style: TextStyle(fontSize: 20)),
              title: Text(st.tr('母语', 'Native language')),
              subtitle: Text(st.tr('老师纠正错误时，💡 那行解释用你的母语写', 'The 💡 explanation is written in this language')),
              trailing: Text(st.langLabel(st.nativeLang), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600)),
              onTap: () async {
                final v = await showPickSheet<String>(
                  context,
                  title: st.tr('母语', 'Native language'),
                  current: st.nativeLang,
                  options: [for (final l in K.userLangs) SheetOption(value: l['id'].toString(), title: st.langLabel(l['id'].toString()))],
                );
                if (v != null) await st.setValue('native_lang', v);
              },
            ),
          ),
          const SizedBox(height: 8),
          AppCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Text('🗣️', style: TextStyle(fontSize: 20)),
              title: Text(st.tr('自定义语言', 'Custom languages')),
              subtitle: Text(st.tr('添加任意语言（韩语 / 葡萄牙语 / 意大利语…）并自选朗读音色', 'Add any language (Korean / Portuguese / Italian…) with your own voice')),
              trailing: Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
              onTap: () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CustomLangPage()));
              },
            ),
          ),

          // ---------- 老师的声音 ----------
          SectionTitle(st.tr('老师的声音', 'Tutor voice')),
          AppCard(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
            child: Column(
              children: [
                ListTile(
                  leading: const Text('🔊', style: TextStyle(fontSize: 20)),
                  title: Text(st.tr('音色', 'Voice')),
                  subtitle: Text('${_voiceName(st.cfg['voice'].toString())} · ${st.langName(st.aiLang)}'),
                  trailing: Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                  onTap: () async {
                    final v = await showPickSheet<String>(
                      context,
                      title: st.tr('音色（${st.langName(st.aiLang)}）', 'Voice (${st.langName(st.aiLang)})'),
                      current: st.cfg['voice'].toString(),
                      options: [for (final vv in voices) SheetOption(value: vv['id'].toString(), title: (vv['name'] ?? '').toString(), subtitle: st.voiceTag(vv))],
                    );
                    if (v != null) await st.setVoice(v);
                  },
                ),
                Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.5)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                  child: Column(
                    children: [
                      Row(children: [
                        Text(st.tr('语速', 'Speech rate'), style: const TextStyle(fontWeight: FontWeight.w600)),
                        const Spacer(),
                        Text('${rate >= 0 ? '+' : ''}$rate%', style: TextStyle(fontWeight: FontWeight.w700, color: cs.primary)),
                      ]),
                      Slider(
                        value: rate.toDouble().clamp(-20, 30),
                        min: -20,
                        max: 30,
                        divisions: 10,
                        label: '${rate >= 0 ? '+' : ''}$rate%',
                        onChanged: (v) => setState(() => st.cfg['rate'] = v.round()),
                        onChangeEnd: (v) => st.setValue('rate', v.round()),
                      ),
                      Row(children: [
                        Text(st.tr('句间停顿', 'Pause between sentences'), style: const TextStyle(fontWeight: FontWeight.w600)),
                        const Spacer(),
                        Text('${gap.toStringAsFixed(2)}s', style: TextStyle(fontWeight: FontWeight.w700, color: cs.primary)),
                      ]),
                      Slider(
                        value: gap.clamp(0.05, 0.5),
                        min: 0.05,
                        max: 0.5,
                        divisions: 45,
                        label: '${gap.toStringAsFixed(2)}s',
                        onChanged: (v) => setState(() => st.cfg['sentence_gap'] = double.parse(v.toStringAsFixed(2))),
                        onChangeEnd: (v) => st.setValue('sentence_gap', double.parse(v.toStringAsFixed(2))),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(st.tr('两个句子之间的停顿时长。越小越连贯，建议 0.10–0.20 秒。', 'Silence between two sentences. Smaller = smoother; 0.10–0.20 s recommended.'), style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
                      ),
                    ],
                  ),
                ),
                SwitchListTile(
                  secondary: const Text('🔁', style: TextStyle(fontSize: 18)),
                  title: Text(st.tr('自动朗读老师的回复', 'Automatically read the tutor\'s replies')),
                  value: st.cfg['autoplay'] == true,
                  onChanged: (v) => st.setValue('autoplay', v),
                ),
              ],
            ),
          ),

          AppCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Text('🩺', style: TextStyle(fontSize: 20)),
              title: Text(st.tr('语音诊断', 'Voice diagnostics')),
              subtitle: Text(st.tr('朗读没声音时点这里：测试朗读并查看每一步日志', 'If playback is silent: run a test and view the log')),
              trailing: Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TtsDiagPage())),
            ),
          ),

          // ---------- 语音识别 ----------
          SectionTitle(st.tr('语音识别（本地 Whisper · 免费离线）', 'Speech recognition (local Whisper · free & offline)')),
          AppCard(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                  child: Text(
                    st.tr('识别语言自动跟随「我的语言」。模型从 hf-mirror（国内镜像）直接下载到手机，首次下载后即可离线识别；默认建议 base（约 290MB）。',
                        'Recognition language follows "My language". Models download straight from hf-mirror to your phone and work offline afterwards; base (~290 MB) is recommended.'),
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.5),
                  ),
                ),
                for (final size in ['tiny', 'base', 'small'])
                  Builder(builder: (context) {
                    final files = WhisperService.modelFiles[size]!;
                    var totalMb = 0.0;
                    for (final f in files) {
                      totalMb += (f[2] as int) / 1048576.0;
                    }
                    final done = WhisperService.isDownloaded(st, size);
                    final sel = st.cfg['whisper_size'] == size;
                    final prog = _dlProgress[size];
                    final isDl = _downloading == size;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => st.setValue('whisper_size', size),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Icon(sel ? Icons.radio_button_checked : Icons.radio_button_off, size: 20, color: sel ? cs.primary : cs.onSurfaceVariant),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('$size · ${totalMb.round()} MB', style: const TextStyle(fontWeight: FontWeight.w700)),
                                        Text(
                                          size == 'tiny'
                                              ? st.tr('最快 · 准确度一般', 'Fastest · basic accuracy')
                                              : size == 'base'
                                                  ? st.tr('推荐 · 均衡（约 290MB）', 'Recommended · balanced (~290 MB)')
                                                  : st.tr('最准 · 约 925MB，旗舰机再选', 'Most accurate · ~925 MB, flagships only'),
                                          style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (done)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(color: const Color(0x1A10B981), borderRadius: BorderRadius.circular(8)),
                                      child: Text(st.tr('已下载', 'Ready'), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF047857))),
                                    )
                                  else
                                    FilledButton.tonal(
                                      onPressed: _downloading != null ? null : () => _downloadModel(size),
                                      style: FilledButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 12)),
                                      child: Text(isDl ? st.tr('下载中…', 'Downloading…') : st.tr('下载', 'Download'), style: const TextStyle(fontSize: 12)),
                                    ),
                                ],
                              ),
                              if (isDl && prog != null)
                                Padding(
                                  padding: const EdgeInsets.only(left: 28, top: 6, right: 4),
                                  child: Row(
                                    children: [
                                      Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: prog, minHeight: 6))),
                                      const SizedBox(width: 8),
                                      Text('${(prog * 100).round()}%', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),

          // ---------- 外观 ----------
          SectionTitle(st.tr('外观', 'Appearance')),
          AppCard(
            child: Column(
              children: [
                Row(
                  children: [
                    const Text('🎨', style: TextStyle(fontSize: 18)),
                    const SizedBox(width: 10),
                    Text(st.tr('主题', 'Theme'), style: const TextStyle(fontWeight: FontWeight.w600)),
                    const Spacer(),
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment(value: 'light', label: Text(st.tr('浅色', 'Light'))),
                        ButtonSegment(value: 'dark', label: Text(st.tr('深色', 'Dark'))),
                      ],
                      selected: {st.cfg['theme'] == 'dark' ? 'dark' : 'light'},
                      onSelectionChanged: (s) => st.setValue('theme', s.first),
                      showSelectedIcon: false,
                      style: const ButtonStyle(visualDensity: VisualDensity.compact),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text('🌐', style: TextStyle(fontSize: 18)),
                    const SizedBox(width: 10),
                    Text(st.tr('界面语言', 'Interface language'), style: const TextStyle(fontWeight: FontWeight.w600)),
                    const Spacer(),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'zh', label: Text('中文')),
                        ButtonSegment(value: 'en', label: Text('English')),
                      ],
                      selected: {st.uiLang},
                      onSelectionChanged: (s) => st.setValue('ui_lang', s.first),
                      showSelectedIcon: false,
                      style: const ButtonStyle(visualDensity: VisualDensity.compact),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ---------- 关于 ----------
          SectionTitle(st.tr('关于', 'About')),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('EN Speak · ${st.tr('多语种口语陪练（Android 预览版）', 'Multi-language Speaking Practice (Android preview)')}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('v0.1.0 · ${st.tr('德语 / 法语 / 日语 / 英语 / 西班牙语 / 俄语 6 语种 + 自定义语言（提示词 / 风格 / 难度 / 情景 / 评分与桌面版同源）', '6 languages (DE / FR / JA / EN / ES / RU) + custom languages (same logic as desktop: prompts / styles / levels / scenarios / evaluation)')}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                const SizedBox(height: 6),
                SelectableText('https://github.com/haierxion/english-speaking-practice', style: TextStyle(fontSize: 12, color: cs.primary)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> p2(Map<String, dynamic> p) => K.providers;

  Color _hexColor(String hex) {
    var h = hex.replaceAll('#', '');
    if (h.length == 6) h = 'FF$h';
    final v = int.tryParse(h, radix: 16);
    return v == null ? const Color(0xFF6B7280) : Color(v);
  }
}
