import 'package:flutter/material.dart';

import '../core.dart';
import '../globals.dart';
import '../widgets/common.dart';

/// 自定义语言管理页：列出已添加的自定义语言，可添加 / 编辑 / 删除
class CustomLangPage extends StatelessWidget {
  const CustomLangPage({super.key});

  Future<void> _edit(BuildContext context, Map<String, dynamic>? existing) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CustomLangEditPage(existing: existing)));
  }

  @override
  Widget build(BuildContext context) {
    final st = gState;
    final cs = Theme.of(context).colorScheme;
    final list = List<Map<String, dynamic>>.from(st.cfg['custom_langs'] as List? ?? []);
    return Scaffold(
      appBar: AppBar(title: Text(st.tr('自定义语言', 'Custom languages'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text(
              st.tr(
                  '添加后会出现在「AI 回答 / 学习语言」「我的语言」「母语」「翻译」列表里。\n情景名和开场白会自动让 AI 翻译成该语言（需要联网、已填 AI Key）。',
                  'Added languages appear in the AI / learning language, My language, Native language and Translate lists.\nScenario names and openers are auto-translated by AI (needs network + AI key).'),
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant, height: 1.5),
            ),
          ),
          if (list.isEmpty)
            AppCard(
              child: Text(
                st.tr('还没有自定义语言。点下面的按钮添加，例如：韩语、葡萄牙语、意大利语…',
                    'No custom languages yet. Tap below to add one, e.g. Korean, Portuguese, Italian…'),
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
            ),
          for (final c in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${c['name']} · ${c['native']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text('${c['en_name']} · 识别代码 ${c['whisper']} · ${c['voice']}',
                              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    IconButton(onPressed: () => _edit(context, c), icon: const Icon(Icons.edit_outlined, size: 18), tooltip: st.tr('编辑', 'Edit')),
                    IconButton(onPressed: () => _confirmDelete(context, c), icon: const Icon(Icons.delete_outline, size: 18), tooltip: st.tr('删除', 'Delete')),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: () => _edit(context, null),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
            icon: const Icon(Icons.add_rounded),
            label: Text(st.tr('添加自定义语言', 'Add custom language')),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, Map<String, dynamic> c) async {
    final st = gState;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(st.tr('删除自定义语言', 'Delete custom language')),
        content: Text(st.tr('确定删除「${c['name']}」吗？', 'Delete "${c['name']}"?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(st.tr('取消', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(st.tr('删除', 'Delete'))),
        ],
      ),
    );
    if (ok == true) await gState.deleteCustomLang(c['id'].toString());
  }
}

/// 添加 / 编辑自定义语言
class CustomLangEditPage extends StatefulWidget {
  final Map<String, dynamic>? existing;
  const CustomLangEditPage({super.key, this.existing});
  @override
  State<CustomLangEditPage> createState() => _CustomLangEditPageState();
}

class _CustomLangEditPageState extends State<CustomLangEditPage> {
  late final TextEditingController _name, _en, _native, _whisper, _fix;
  String _voice = '';
  bool _saving = false;
  AppState get st => gState;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e == null ? '' : (e['name'] ?? '').toString());
    _en = TextEditingController(text: e == null ? '' : (e['en_name'] ?? '').toString());
    _native = TextEditingController(text: e == null ? '' : (e['native'] ?? '').toString());
    _whisper = TextEditingController(text: e == null ? '' : (e['whisper'] ?? '').toString());
    _fix = TextEditingController(text: e == null ? '' : (e['fix_tts'] ?? '').toString());
    _voice = e == null ? '' : (e['voice'] ?? '').toString();
  }

  @override
  void dispose() {
    for (final c in [_name, _en, _native, _whisper, _fix]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickVoice() async {
    final options = [
      for (final v in K.allVoices)
        SheetOption(value: v['id'].toString(), title: '${v['name']} · ${v['lang']}', subtitle: '${v['id']}  ${v['tag'] ?? ''}'),
    ];
    final v = await showPickSheet<String>(context, title: st.tr('选择朗读音色', 'Pick a TTS voice'), current: _voice, options: options);
    if (v != null) setState(() => _voice = v);
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      showToast(context, st.tr('请填写语言中文名，如：韩语', 'Enter the Chinese display name, e.g. 韩语'));
      return;
    }
    if (_voice.isEmpty) {
      showToast(context, st.tr('请选择朗读音色', 'Pick a TTS voice'));
      return;
    }
    setState(() => _saving = true);
    final en = _en.text.trim();
    final nat = _native.text.trim();
    final data = {
      'name': _name.text.trim(),
      'en_name': en.isEmpty ? _name.text.trim() : en,
      'native': nat.isEmpty ? (en.isEmpty ? _name.text.trim() : en) : nat,
      'whisper': _whisper.text.trim().isEmpty ? 'en' : _whisper.text.trim(),
      'voice': _voice,
      'fix_tts': _fix.text.trim(),
    };
    final id = await st.saveCustomLang(data, editId: widget.existing?['id']?.toString());
    if (!mounted) return;
    showToast(context, st.tr('已保存自定义语言', 'Custom language saved'));
    Navigator.pop(context, id);
  }

  InputDecoration _dec(String hint) => InputDecoration(hintText: hint, border: const OutlineInputBorder(), isDense: true);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isNew = widget.existing == null;
    return Scaffold(
      appBar: AppBar(title: Text(isNew ? st.tr('添加自定义语言', 'Add custom language') : st.tr('编辑自定义语言', 'Edit custom language'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(st.tr('填写语言信息', 'Language info'), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  st.tr('用于：界面显示、AI 指令、语音识别代码和朗读音色。',
                      'Used for: UI display, AI instructions, speech-recognition code and TTS voice.'),
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                TextField(controller: _name, decoration: _dec(st.tr('中文名（显示用），如：韩语', 'Chinese display name, e.g. 韩语'))),
                const SizedBox(height: 10),
                TextField(controller: _en, decoration: _dec(st.tr('英文名，如：Korean', 'English name, e.g. Korean'))),
                const SizedBox(height: 10),
                TextField(controller: _native, decoration: _dec(st.tr('本地名/母语写法，如：한국어', 'Native name, e.g. 한국어'))),
                const SizedBox(height: 10),
                TextField(controller: _whisper, decoration: _dec(st.tr('语音识别代码（Whisper），如：ko', 'Whisper language code, e.g. ko'))),
                const SizedBox(height: 10),
                TextField(controller: _fix, decoration: _dec(st.tr('更正口头语（朗读 Fix 行时用），可留空默认 Correction.', 'Spoken correction word for Fix lines (default: Correction.)'))),
                const SizedBox(height: 12),
                Text(st.tr('朗读音色', 'TTS voice'), style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _pickVoice,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    decoration: BoxDecoration(border: Border.all(color: cs.outlineVariant), borderRadius: BorderRadius.circular(10)),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _voice.isEmpty ? st.tr('点这里选择音色…', 'Tap to choose a voice…') : _voice,
                            style: TextStyle(fontWeight: _voice.isEmpty ? FontWeight.w400 : FontWeight.w600, color: _voice.isEmpty ? cs.onSurfaceVariant : null),
                          ),
                        ),
                        Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  st.tr('可选音色来自微软 edge-tts 的全部内置语音（韩语、意大利语、葡萄牙语、泰语、越南语、粤语等都在里面）。',
                      'Voices come from all built-in Microsoft edge-tts voices (Korean, Italian, Portuguese, Thai, Vietnamese, Cantonese…).'),
                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: Text(st.tr('保存', 'Save')),
          ),
        ],
      ),
    );
  }
}
