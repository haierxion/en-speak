import 'package:flutter/material.dart';

import '../core.dart';
import '../globals.dart';
import '../widgets/common.dart';

const List<List<String>> _dims = [
  ['grammar', '语法', 'Grammar'],
  ['vocabulary', '词汇', 'Vocabulary'],
  ['fluency', '流利度', 'Fluency'],
  ['naturalness', '自然表达', 'Naturalness'],
  ['interaction', '交流互动', 'Interaction'],
];

/// 口语能力评估结果页（对应桌面「结束并评分」弹窗）
class EvalPage extends StatelessWidget {
  final Map<String, dynamic> report;
  const EvalPage({super.key, required this.report});

  @override
  Widget build(BuildContext context) {
    final st = gState;
    final cs = Theme.of(context).colorScheme;
    final cefr = (report['cefr'] ?? '').toString();
    final lv = K.levels.firstWhere((l) => (l['code'] ?? '') == cefr, orElse: () => <String, dynamic>{});
    final bandName = lv.isNotEmpty ? st.levelLabel(lv) : cefr;
    final overall = (report['overall'] as num?)?.toInt() ?? 0;
    final scores = Map<String, dynamic>.from(report['scores'] as Map? ?? {});
    final summary = (report['summary'] ?? '').toString();
    final msgs = (report['messages'] as num?)?.toInt() ?? 0;
    List<String> list(String k) => (report[k] as List? ?? []).map((e) => e.toString()).toList();

    Widget section(String title, List<String> items) {
      if (items.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              ...items.map((t) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(padding: const EdgeInsets.only(top: 7, right: 8), child: Container(width: 5, height: 5, decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle))),
                        Expanded(child: Text(t, style: TextStyle(fontSize: 13.5, height: 1.55, color: cs.onSurfaceVariant))),
                      ],
                    ),
                  )),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(st.tr('📊 口语能力评估', '📊 Speaking evaluation'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 92,
                height: 92,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 92,
                      height: 92,
                      child: CircularProgressIndicator(
                        value: overall.clamp(0, 100) / 100,
                        strokeWidth: 8,
                        backgroundColor: cs.primaryContainer.withValues(alpha: 0.55),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('$overall', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                        Text(st.tr('综合', 'Overall'), style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(st.tr('CEFR 等级', 'CEFR level'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                          decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(8)),
                          child: Text(bandName, style: TextStyle(fontWeight: FontWeight.w700, color: cs.onPrimaryContainer)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${st.tr('依据 CEFR 欧洲语言共同参考框架评估', 'Assessed against the CEFR')}${msgs > 0 ? ' · ${st.tr('共 $msgs 句发言', '$msgs learner turns')}' : ''}',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                    if (summary.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(summary, style: TextStyle(fontSize: 13.5, height: 1.55, color: cs.onSurfaceVariant)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          AppCard(
            child: Column(
              children: _dims.map((d) {
                final v = ((scores[d[0]] as num?)?.toInt() ?? 0).clamp(0, 100);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      SizedBox(width: 78, child: Text(st.isEn ? d[2] : d[1], style: const TextStyle(fontSize: 13))),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(value: v / 100, minHeight: 8, backgroundColor: cs.surfaceContainerHighest),
                        ),
                      ),
                      SizedBox(width: 36, child: Text('$v', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700))),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
          section(st.tr('✅ 做得好的地方', '✅ What you did well'), list('strengths')),
          section(st.tr('💡 可以提升的地方', '💡 What to improve'), list('improvements')),
          section(st.tr('🚀 下一步建议', '🚀 Next steps'), list('advice')),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: Text(st.tr('继续练习', 'Keep practising')),
          ),
        ],
      ),
    );
  }
}
