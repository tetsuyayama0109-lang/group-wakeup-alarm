import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'alarm_screen.dart';
import 'call_screen.dart';
import 'chat_screen.dart';
import 'incoming_call_screen.dart';
import 'library_screen.dart';
import 'record_screen.dart';
import 'records_screen.dart';
import 'world_screen.dart';

/// ホーム：グループのみんなの起床状況。
class GroupScreen extends StatelessWidget {
  const GroupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    void open(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${state.groupName} · ${state.members.length}人',
                        style: const TextStyle(color: AppColors.muted, fontSize: 13),
                      ),
                      const Text('今朝のみんな', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
                      if (state.inviteCode != null)
                        InkWell(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: state.inviteCode!));
                            showToast(context, '招待コードをコピーしました。友だちに送ってください');
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              '招待コード ${state.inviteCode}（タップでコピー）',
                              style: const TextStyle(
                                color: AppColors.accent,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatMinute(state.nowMinute),
                      style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${state.awakeCount}/${state.members.length}人 起きた',
                      style: const TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _NavTile(icon: Icons.chat_bubble_outline, label: 'チャット', onTap: () => open(const ChatScreen())),
                _NavTile(icon: Icons.calendar_month_outlined, label: '記録', onTap: () => open(const RecordsScreen())),
                _NavTile(icon: Icons.public, label: '世界', onTap: () => open(const WorldScreen())),
                _NavTile(icon: Icons.library_music_outlined, label: 'ライブラリ', onTap: () => open(const LibraryScreen())),
              ],
            ),
            const SizedBox(height: 12),
            if (state.hasMe) _MemberCard(member: state.me) else const Center(child: CircularProgressIndicator()),
            for (final m in state.others) ...[
              const SizedBox(height: 8),
              _MemberCard(
                member: m,
                onVoice: () => open(RecordScreen(memberId: m.id)),
                onCall: () => open(CallScreen(memberId: m.id)),
              ),
            ],
            const SizedBox(height: 20),
            const Text(
              '寝ている側の画面（デモ）',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: () => open(const AlarmScreen()), child: const Text('アラーム画面')),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: state.others.isEmpty
                        ? null
                        : () => open(IncomingCallScreen(callerId: state.others.first.id)),
                    child: const Text('着信画面'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(44, 56),
            padding: EdgeInsets.zero,
            backgroundColor: AppColors.card,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: AppColors.accent, size: 20),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.member, this.onVoice, this.onCall});

  final Member member;
  final VoidCallback? onVoice;
  final VoidCallback? onCall;

  String get _note {
    final base = switch (member.status) {
      WakeStatus.awake => '${formatMinute(member.wokeMinute!)}に起きた',
      _ => '${formatMinute(member.plannedMinute)}予定',
    };
    return member.voicesReceived > 0 ? '$base · 声${member.voicesReceived}件' : base;
  }

  @override
  Widget build(BuildContext context) {
    final sleeping = member.status == WakeStatus.sleeping && onVoice != null;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        children: [
          Row(
            children: [
              Avatar(member.initial),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(member.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(_note, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              StatusPill(member.status),
            ],
          ),
          if (sleeping) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onVoice,
                    icon: const Icon(Icons.mic_none, size: 18),
                    label: const Text('声を送る'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: onCall,
                  icon: const Icon(Icons.call_outlined, size: 18),
                  label: const Text('電話'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
