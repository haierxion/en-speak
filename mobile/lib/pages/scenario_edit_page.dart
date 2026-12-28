import 'package:flutter/material.dart';

import '../core.dart';
import '../globals.dart';
import '../services/llm.dart';
import '../widgets/common.dart';

const List<String> _emojis = [
  '☕', '🍽️', '🏨', '✈️', '💼', '🗺️', '🩺', '🛍️', '🏦', '🏥', '🏫', '📚', '💻', '📱', '🚗', '🚌',
  '🚇', '🏠', '🛒', '📦', '📮', '📞', '🎬', '🎵', '⚽', '🍔', '🍕', '🍜', '🍣', '🎂', '💬', '🐶', '🐱', '🌍', '🎓', '💡',
];

/// 新建 / 编辑自定义情景（对应桌面自定义情景弹窗）
class ScenarioEditPage extends StatefulWidget {
  final Map<String, dynamic>? existing;
  const ScenarioEditPage({super.key, this.existing});
  @override
  State<ScenarioEditPage> createState() => _ScenarioEditPageState();
}

class _ScenarioEditPageState extends State<ScenarioEditPage> {
  late final TextEditingController _name, _en, _icon, _desc, _opener, _role, _idea;
  bool _generating = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e == null ? '' : (e['name'] ?? '').toString());
    _en = TextEditingController(text: e == null ? '' : (e['en'] ?? '').toString());
    _icon = TextEditingController(text: e == null ? '💬' : (e['icon'] ?? '💬').toString());
    _desc = TextEditingController(text: e == null ? '' : (e['desc'] ?? '').toString());
    _opener = TextEditingController(text: e == null ? '' : (e['opener'] ?? '').toString());
    _role = TextEditingController(text: e == null ? '' : (e['role'] ?? '').toString());
    _idea = TextEditingController();
  }

  @override
  void dispose() {
    for (final c in [_name, _en, _icon, _desc, _opener, _role, _idea]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _generate() async {
    final st = gState;
    final idea = _idea.text.trim();
    if (idea.isEmpty) {
      showToast(context, st.tr('先输入一句场景想法，比如「去银行开户」', 'Type an idea first, e.g. "open a bank account"'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _generating = true);
    try {
      final r = await LlmService.generateScenario(st, idea);
      if (!mounted) return;
      setState(() {
        if ((r['name'] ?? '').toString().isNotEmpty) _name.text = r['name'];
        if ((r['en'] ?? '').toString().isNotEmpty) _en.text = r['en'];
        if ((r['icon'] ?? '').toString().isNotEmpty) _icon.text = r['icon'];
        if ((r['desc'] ?? '').toString().isNotEmpty) _desc.text = r['desc'];
        if ((r['opener'] ?? '').toString().isNotEmpty) _opener.text = r['opener'];
        if ((r['role'] ?? '').toString().isNotEmpty) _role.text = r['role'];
      });
      showToast(context, st.tr('已生成，可以再修改后保存', 'Generated — tweak and save'));
    } catch (e) {
      if (mounted) showToast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _save() async {
    final st = gState;
    if (_name.text.trim().isEmpty) {
      showToast(context, st.tr('请填写情景名称', 'Please enter a scenario name'));
      return;
    }
    setState(() => _saving = true);
    final id = await st.saveCustomScenario({
      'name': _name.text.trim(),
      'en': _en.text.trim(),
      'icon': _icon.text.trim().isEmpty ? '💬' : _icon.text.trim(),
      'desc': _desc.text.trim(),
      'opener': _opener.text.trim(),
      'role': _role.text.trim(),
    }, editId: widget.existing?['id']?.toString());
    if (!mounted) return;
    Navigator.pop(context, id);
  }

  Future<void> _delete() async {
    final st = gState;
    final id = widget.existing?['id']?.toString();
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(st.tr('删除自定义情景', 'Delete custom scenario')),
        content: Text(st.tr('确定删除「${widget.existing!['name']}」吗？', 'Delete "${widget.existing!['name']}"?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(st.tr('取消', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(st.tr('删除', 'Delete'))),
        ],
      ),
    );
    if (ok != true) return;
    await st.deleteCustomScenario(id);
    if (mounted) Navigator.pop(context);
  }

  InputDecoration _dec(String hint) => InputDecoration(hintText: hint, border: const OutlineInputBorder(), isDense: true);

  @override
  Widget build(BuildContext context) {
    final st = gState;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? st.tr('新建自定义情景', 'New custom scenario') : st.tr('编辑自定义情景', 'Edit custom scenario')),
        actions: [
          if (widget.existing != null) IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline), tooltip: st.tr('删除', 'Delete')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('✨ ${st.tr('AI 一键生成', 'AI generate')}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(st.tr('输入一句想法，自动填好下面的内容（也可以跳过，自己手填）', 'Type an idea and the fields below get filled in (or skip and fill them yourself)'),
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _idea,
                        textInputAction: TextInputAction.done,
                        decoration: _dec(st.tr('例如：去银行开账户 / 和室友讨论周末计划…', 'e.g. open a bank account / plan the weekend with a roommate…')),
                        onSubmitted: (_) => _generate(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(onPressed: _generating ? null : _generate, child: _generating ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Text(st.tr('生成', 'Generate'))),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(controller: _name, maxLength: 20, decoration: _dec(st.tr('情景名称（中文名，如：银行开户）', 'Name (e.g. Bank Account)'))..copyWith(counterText: '')),
                const SizedBox(height: 10),
                TextField(controller: _en, maxLength: 32, decoration: _dec(st.tr('英文名，如 Bank Account', 'Short English name, e.g. Bank Account'))..copyWith(counterText: '')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    SizedBox(width: 76, child: TextField(controller: _icon, maxLength: 4, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20), decoration: _dec('💬')..copyWith(counterText: ''))),
                    const SizedBox(width: 6),
                    Expanded(
                      child: SizedBox(
                        height: 42,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _emojis.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 2),
                          itemBuilder: (_, i) => InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => setState(() => _icon.text = _emojis[i]),
                            child: Padding(padding: const EdgeInsets.all(6), child: Text(_emojis[i], style: const TextStyle(fontSize: 20))),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(controller: _desc, maxLength: 160, maxLines: 2, decoration: _dec(st.tr('场景介绍：你扮演谁、老师扮演谁、练习什么', 'Description: who you play, who the tutor plays, what you practise'))..copyWith(counterText: '')),
                const SizedBox(height: 10),
                TextField(controller: _opener, maxLength: 200, decoration: _dec(st.tr('试试这样说：学习者开口的第一句（可选）', 'First line for the learner (optional)'))..copyWith(counterText: '')),
                const SizedBox(height: 10),
                TextField(controller: _role, maxLines: 4, maxLength: 800, decoration: _dec(st.tr('老师的角色设定：告诉 AI 扮演谁、怎么聊', 'Tutor role prompt: who the AI plays and how to talk'))),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: Text(st.tr('保存情景', 'Save scenario')),
          ),
        ],
      ),
    );
  }
}
