import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// せかいの朝クラブ：世界の同じ時間帯に起きる人から声が届く。
class WorldScreen extends StatelessWidget {
  const WorldScreen({super.key});

  static const _hours = [5, 6, 7, 8];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('せかいの朝クラブ', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          SegmentTabs(
            labels: [for (final h in _hours) '$h時台'],
            selected: _hours.indexOf(state.worldHour),
            onSelect: (i) => state.setWorldHour(_hours[i]),
          ),
          const SizedBox(height: 10),
          Text(
            state.worldIsSample
                ? 'それぞれの国の${state.worldHour}時台に起きる人のグループです。届く声は自動チェック済みです。'
                : '世界中で${state.worldHour}時台に起きる人のグループです。',
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          if (!state.worldIsSample) ...[
            const SizedBox(height: 40),
            const Icon(Icons.public, size: 48, color: AppColors.muted),
            const SizedBox(height: 12),
            const Text(
              'まだ世界からの声はありません。\n世界の人とつながる仕組みは準備中です。できあがったら、ここに声が届きます。',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 14, height: 1.7),
            ),
          ],
          if (state.worldIsSample) ...[
            const SizedBox(height: 10),
            Material(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(12),
              child: SwitchListTile(
                value: state.worldWakeEnabled,
                onChanged: (_) => state.toggleWorldWake(),
                title: const Text('世界の声でも起こしてもらう', style: TextStyle(fontSize: 14)),
                activeTrackColor: AppColors.answer,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
          for (final v in state.worldVoices) ...[
            const SizedBox(height: 10),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Avatar(v.name.characters.first, size: 40),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${v.name} · ${v.country}',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                            Text(
                              '現地 ${state.worldHour}:${v.minuteInHour.toString().padLeft(2, '0')}に起きた · 0:${v.seconds.toString().padLeft(2, '0')}',
                              style: const TextStyle(color: AppColors.muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '${v.name}さんの声を再生',
                        onPressed: () {},
                        icon: const Icon(Icons.play_arrow, color: AppColors.accent),
                        style: IconButton.styleFrom(backgroundColor: AppColors.avatar, minimumSize: const Size(44, 44)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('${v.caption}（自動翻訳）', style: const TextStyle(fontSize: 13)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            backgroundColor: state.thanked(v.id) ? AppColors.greenBg : AppColors.avatar,
                            foregroundColor: state.thanked(v.id) ? AppColors.green : AppColors.text,
                          ),
                          onPressed: () => state.thankWorld(v.id),
                          child: Text(state.thanked(v.id) ? 'ありがとうを送った' : 'ありがとう'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(64, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: () {
                          state.reportWorld(v.id);
                          showToast(context, '${v.name}さんの声を通報しました。確認が終わるまで表示しません');
                        },
                        child: const Text('通報', style: TextStyle(fontSize: 12)),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(64, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: () {
                          state.blockWorld(v.id);
                          showToast(context, '${v.name}さんをブロックしました。今後この人の声は届きません');
                        },
                        child: const Text('ブロック', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (state.worldIsSample) ...[
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(44, 52)),
              onPressed: () => showToast(context, '録音して送る機能はこれから作ります'),
              child: Text('世界の${state.worldHour}時台のみんなに声を届ける'),
            ),
          ],
        ],
      ),
    );
  }
}
