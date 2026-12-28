import 'package:flutter/material.dart';

import '../core.dart';
import '../globals.dart';

void showToast(BuildContext ctx, String msg, {bool error = false}) {
  final m = ScaffoldMessenger.maybeOf(ctx);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: error ? const Color(0xFFB91C1C) : null,
    behavior: SnackBarBehavior.floating,
    duration: Duration(seconds: error ? 5 : 2),
  ));
}

class SheetOption<T> {
  final T value;
  final String title;
  final String? subtitle;
  final String? leading;
  final String? trailing;
  final bool danger;
  const SheetOption({required this.value, required this.title, this.subtitle, this.leading, this.trailing, this.danger = false});
}

/// 底部选择器（替代桌面下拉）
Future<T?> showPickSheet<T>(BuildContext ctx, {required String title, required List<SheetOption<T>> options, T? current}) {
  final st = gState;
  return showModalBottomSheet<T>(
    context: ctx,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) {
      final maxH = MediaQuery.of(c).size.height * 0.72;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(title, style: Theme.of(c).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 12),
                  itemCount: options.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 56),
                  itemBuilder: (_, i) {
                    final o = options[i];
                    final sel = o.value == current;
                    return ListTile(
                      leading: o.leading != null
                          ? Text(o.leading!, style: const TextStyle(fontSize: 20))
                          : (sel ? Icon(Icons.check_circle, color: Theme.of(c).colorScheme.primary) : const SizedBox(width: 24)),
                      title: Text(o.title, style: TextStyle(fontWeight: sel ? FontWeight.w700 : FontWeight.w500, color: o.danger ? Colors.red : null)),
                      subtitle: o.subtitle != null && o.subtitle!.isNotEmpty ? Text(o.subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis) : null,
                      trailing: sel && o.leading != null ? Icon(Icons.check, color: Theme.of(c).colorScheme.primary) : null,
                      onTap: () => Navigator.pop(c, o.value),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// 通用卡片容器
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.color});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: color ?? Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      padding: padding,
      child: child,
    );
  }
}

/// 设置页分组标题
class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
    );
  }
}
