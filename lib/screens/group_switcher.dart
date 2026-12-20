import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'onboarding_screen.dart';

/// 入っているグループの一覧。タップで切り替え、下から新しいグループを作る・招待コードで入る。
Future<void> showGroupSwitcher(BuildContext context) async {
  final state = AppScope.of(context);
  final actions = state.groups;
  if (actions == null) return;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.sheet,
    showDragHandle: true,
    builder: (sheet) => FutureBuilder(
      future: actions.list(),
      builder: (sheet, snap) {
        final groups = snap.data;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('グループ', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                const SizedBox(height: 4),
                const Text('いくつでも入れます。タップで切り替えます', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                const SizedBox(height: 8),
                if (groups == null)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  for (final g in groups)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Avatar(g.name.isEmpty ? '？' : g.name.characters.first, size: 36),
                      title: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      trailing: g.id == state.backend?.groupId
                          ? const Icon(Icons.check_circle, color: AppColors.accent)
                          : const Icon(Icons.chevron_right, color: AppColors.muted),
                      onTap: g.id == state.backend?.groupId
                          ? () => Navigator.of(sheet).pop()
                          : () async {
                              Navigator.of(sheet).pop();
                              await actions.switchTo(g.id);
                            },
                    ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(sheet).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                          appBar: AppBar(title: const Text('グループを追加')),
                          body: OnboardingScreen(onCreate: actions.create, onJoin: actions.join),
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.group_add_outlined),
                  label: const Text('グループを作る・招待コードで入る'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
