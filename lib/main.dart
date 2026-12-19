import 'package:material_ui/material_ui.dart';

import 'screens/group_screen.dart';
import 'state/app_state.dart';
import 'theme.dart';

void main() {
  runApp(GroupWakeupApp(state: AppState()));
}

class GroupWakeupApp extends StatelessWidget {
  const GroupWakeupApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        title: 'グループ目覚まし',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('ja'),
        home: const GroupScreen(),
      ),
    );
  }
}
