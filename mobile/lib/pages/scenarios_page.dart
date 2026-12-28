import 'package:flutter/material.dart';

import '../core.dart';
import '../globals.dart';
import '../widgets/common.dart';
import 'scenario_edit_page.dart';

/// 🎭 情景页：内置情景 + 自定义情景
class ScenariosPage extends StatelessWidget {
  final ValueChanged<int> onGoTab; // 0=对话 2=语音
  const ScenariosPage({super.key, required this.onGoTab});

  Future<void> _openScenario(BuildContext context, Map<String, dynamic> sc) async {
    final st = gState;
    if (sc['voice_only'] == true) {
      onGoTab(2);
      return;
    }
    await gTts.stop();
    await st.selectScenario(sc['id'].toString());
    onGoTab(0);
  }

  Future<void> _edit(BuildContext context, Map<String, dynamic> sc) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScenarioEditPage(existing: sc)));
  }

  Future<void> _create(BuildContext context) async {
    final id = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const ScenarioEditPage()));
    if (id == null) return;
    await gState.selectScenario(id);
    onGoTab(0);
  }

  Widget _card(BuildContext context, Map<String, dynamic> sc, {bool custom = false}) {
    final st = gState;
    final cs = Theme.of(context).colorScheme;
    final active = st.scenario == sc['id'];
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _openScenario(context, sc),
      child: Container(
        decoration: BoxDecoration(
          color: active ? cs.primaryContainer.withValues(alpha: 0.55) : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: active ? cs.primary : cs.outlineVariant.withValues(alpha: 0.6)),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: cs.primaryContainer.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(12)),
                  child: Text(st.scIcon(sc), style: const TextStyle(fontSize: 21)),
                ),
                const Spacer(),
                if (custom) ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _edit(context, sc),
                    child: Padding(padding: const EdgeInsets.all(6), child: Icon(Icons.edit_outlined, size: 17, color: cs.onSurfaceVariant)),
                  ),
                ],
                if (active) Icon(Icons.check_circle, size: 18, color: cs.primary),
              ],
            ),
            const SizedBox(height: 8),
            Text(st.scName(sc), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text((sc['en'] ?? '').toString(), style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 6),
            Expanded(
              child: Text(
                st.scDesc(sc),
                style: TextStyle(fontSize: 11.5, height: 1.45, color: cs.onSurfaceVariant),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = gState;
    final cs = Theme.of(context).colorScheme;
    final custom = st.customScenarios;
    return Scaffold(
      appBar: AppBar(
        title: Text(st.tr('🎭 情景', '🎭 Scenarios')),
        actions: [
          IconButton(tooltip: st.tr('新建自定义情景', 'New custom scenario'), onPressed: () => _create(context), icon: const Icon(Icons.add_rounded)),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
            child: Text(st.tr('系统情景', 'Built-in'), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
          ),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.92,
            children: [for (final sc in K.scenarios) _card(context, sc)],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
            child: Text(st.tr('自定义情景', 'Custom'), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
          ),
          if (custom.isEmpty)
            AppCard(
              child: Text(
                st.tr('还没有自定义情景。点右上角 ＋ 或下面的按钮，可以自己填，也可以输入一句想法让 AI 一键生成。',
                    'No custom scenarios yet. Tap ＋ or the button below to create one yourself — or type an idea and let AI generate it.'),
                style: TextStyle(fontSize: 13, height: 1.55, color: cs.onSurfaceVariant),
              ),
            )
          else
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.92,
              children: [for (final sc in custom) _card(context, sc, custom: true)],
            ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () => _create(context),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
            icon: const Icon(Icons.add_rounded),
            label: Text(st.tr('新建自定义情景', 'New custom scenario')),
          ),
        ],
      ),
    );
  }
}
