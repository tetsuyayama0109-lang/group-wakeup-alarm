import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import '../widgets/time_wheel.dart';
import '../widgets/common.dart';
import 'alarm_screen.dart';
import 'call_screen.dart';
import 'chat_screen.dart';
import 'home_shell.dart';
import 'incoming_call_screen.dart';
import 'group_switcher.dart';
import 'library_screen.dart';
import 'record_screen.dart';
import 'sleep_screen.dart';
import 'records_screen.dart';
import 'world_screen.dart';

/// ホーム：グループのみんなの起床状況。
class GroupScreen extends StatelessWidget {
  const GroupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    void open(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    void tab(int i, Widget screen) {
      final shell = HomeShell.maybeOf(context);
      shell == null ? open(screen) : shell.select(i);
    }

    bool isMe(Member m) => m.id == state.myId;
    final late = state.members.where((m) => m.status == WakeStatus.sleeping).length;
    int rank(Member m) => switch (m.status) {
      WakeStatus.sleeping => isMe(m) ? 1 : 0,
      WakeStatus.beforeAlarm => 2,
      WakeStatus.awake => 3,
    };
    final ordered = [...state.members]..sort((a, b) => rank(a).compareTo(rank(b)));

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    button: state.groups != null,
                    label: 'グループを切り替える',
                    child: InkWell(
                      onTap: state.groups == null ? null : () => showGroupSwitcher(context),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Flexible(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: state.groupName,
                                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                                    ),
                                    TextSpan(
                                      text: '　${state.members.length}人',
                                      style: const TextStyle(color: AppColors.muted, fontSize: 13),
                                    ),
                                  ],
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (state.groups != null) const Icon(Icons.expand_more, color: AppColors.muted, size: 20),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (state.inviteCode != null)
                  OutlinedButton(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: state.inviteCode!));
                      showToast(context, '招待コードをコピーしました。友だちに送ってください');
                    },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 36),
                      backgroundColor: Colors.transparent,
                      foregroundColor: AppColors.accent,
                      side: const BorderSide(color: Color(0x885CF2D6)),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: Text(
                      '招待コード ${state.inviteCode}',
                      style: const TextStyle(fontFamily: numberFont, fontFamilyFallback: numberFallback, fontSize: 13),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (state.hasMe)
              _AlarmCard(
                onSleep: () {
                  // iPhoneでは、このタップのうちに音を鳴らせる状態にしておく
                  state.voice.unlock();
                  open(const SleepScreen());
                },
              ),
            const SizedBox(height: 12),
            Center(
              child: WakeRing(
                time: formatMinute(state.nowMinute),
                awake: state.awakeCount,
                total: state.members.length,
                late: late,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _NavTile(
                  icon: Icons.chat_bubble_outline,
                  label: 'チャット',
                  onTap: () => tab(HomeShellState.chat, const ChatScreen()),
                ),
                _NavTile(
                  icon: Icons.calendar_month_outlined,
                  label: '記録',
                  onTap: () => tab(HomeShellState.records, const RecordsScreen()),
                ),
                _NavTile(icon: Icons.public, label: '世界', onTap: () => tab(HomeShellState.world, const WorldScreen())),
                _NavTile(
                  icon: Icons.library_music_outlined,
                  label: 'ライブラリ',
                  onTap: () => tab(HomeShellState.library, const LibraryScreen()),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const _WalkieCard(),
            if (state.voicesForMe.isNotEmpty) ...[const SizedBox(height: 12), const _ReceivedVoices()],
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 16, 4, 8),
              child: Text(
                '今朝のみんな',
                style: TextStyle(color: AppColors.muted, fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
            if (!state.hasMe) const Center(child: CircularProgressIndicator()),
            for (final m in ordered) ...[
              if (isMe(m))
                _MemberCard(
                  member: m,
                  onWake: () {
                    state.wakeUp();
                    showToast(context, 'おはよう！みんなに「起きた」と通知しました');
                  },
                )
              else
                _MemberCard(
                  member: m,
                  onVoice: () => open(RecordScreen(memberId: m.id)),
                  onCall: () => open(CallScreen(memberId: m.id)),
                ),
              const SizedBox(height: 8),
            ],
            if (state.backend == null) ...[
              const SizedBox(height: 12),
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
            minimumSize: const Size(44, 62),
            padding: EdgeInsets.zero,
            backgroundColor: AppColors.card,
            side: const BorderSide(color: AppColors.cardLine),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
  const _MemberCard({required this.member, this.onVoice, this.onCall, this.onWake});

  final Member member;
  final VoidCallback? onVoice;
  final VoidCallback? onCall;
  final VoidCallback? onWake;

  bool get _late => member.status == WakeStatus.sleeping;

  String get _note {
    final base = switch (member.status) {
      WakeStatus.awake => '${formatMinute(member.wokeMinute!)}に起きた',
      WakeStatus.sleeping => '寝坊中 · ${formatMinute(member.plannedMinute)}予定',
      WakeStatus.beforeAlarm => '${formatMinute(member.plannedMinute)}に起きる予定',
    };
    return member.voicesReceived > 0 && member.status != WakeStatus.awake ? '$base · 声${member.voicesReceived}件' : base;
  }

  @override
  Widget build(BuildContext context) {
    final awake = member.status == WakeStatus.awake;
    final noteColor = awake ? AppColors.accent : (_late ? AppColors.late : AppColors.muted);
    return AppCard(
      padding: const EdgeInsets.all(12),
      borderColor: _late ? AppColors.lateLine : null,
      background: _late ? AppColors.lateBg : null,
      child: Column(
        children: [
          Row(
            children: [
              Avatar(member.initial, size: 42, highlight: awake, ringed: _late),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(member.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    Text(
                      _note,
                      style: TextStyle(
                        color: noteColor,
                        fontSize: 13,
                        fontWeight: awake || _late ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              if (onWake != null && !awake)
                OutlinedButton(onPressed: onWake, child: const Text('起きた！'))
              else if (awake)
                const Text(
                  '☀ 起きた',
                  style: TextStyle(color: AppColors.accent, fontWeight: FontWeight.w700, fontSize: 13),
                )
              else if (!_late)
                StatusPill(member.status),
            ],
          ),
          // ほかのメンバーには、いつでも声を送れる・電話できる（寝坊中の人は目立たせる）
          if (onVoice != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _late
                      ? FilledButton.icon(
                          onPressed: onVoice,
                          icon: const Icon(Icons.mic_none, size: 18),
                          label: const Text('声を送る'),
                        )
                      : OutlinedButton.icon(
                          onPressed: onVoice,
                          icon: const Icon(Icons.mic_none, size: 18),
                          label: const Text('声を送る'),
                        ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onCall,
                    icon: const Icon(Icons.call_outlined, size: 18),
                    label: const Text('電話'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 自分のアラーム：時刻の変更、オン・オフ、おやすみモード。
class _AlarmCard extends StatelessWidget {
  const _AlarmCard({required this.onSleep});

  final VoidCallback onSleep;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final minute = state.me.plannedMinute;

    Future<void> pick() async {
      final t = await showWakeTimePicker(context, minute);
      if (t == null) return;
      state.setAlarmTime(t);
      if (context.mounted) showToast(context, 'アラームを${formatMinute(t)}にしました。みんなにも表示されます');
    }

    final groupWake = state.groupWake;
    Future<void> pickForGroup() async {
      final t = await showWakeTimePicker(context, groupWake?.minute ?? minute, title: 'みんなの起きる時刻');
      if (t == null) return;
      state.setGroupWakeTime(t);
      if (context.mounted) showToast(context, 'みんなのアラームを${formatMinute(t)}にしました');
    }

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.alarm, color: AppColors.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  button: true,
                  label: 'アラームの時刻を変える',
                  child: InkWell(
                    onTap: pick,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('アラーム', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                          Row(
                            children: [
                              Text(
                                formatMinute(minute),
                                style: TextStyle(
                                  fontFamily: numberFont,
                                  fontFamilyFallback: numberFallback,
                                  fontSize: 30,
                                  height: 1.1,
                                  color: state.alarmOn ? AppColors.text : AppColors.muted,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(Icons.edit, size: 16, color: AppColors.muted),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Switch(
                value: state.alarmOn,
                onChanged: state.setAlarmOn,
                activeThumbColor: AppColors.onAccent,
                activeTrackColor: AppColors.accent,
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: pick,
              icon: const Icon(Icons.schedule, size: 18),
              label: const Text('時刻を設定'),
            ),
          ),
          const SizedBox(height: 8),
          Material(
            color: AppColors.neutralBg,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: pickForGroup,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.groups_outlined, size: 20, color: AppColors.accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            groupWake == null ? 'みんなの起きる時刻を決める' : 'みんなの起きる時刻  ${formatMinute(groupWake.minute)}',
                            style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            groupWake == null
                                ? '決めると、メンバー全員のアラームがその時刻になります'
                                : '${groupWake.byName.isEmpty ? 'メンバー' : groupWake.byName}さんが決めました・タップで変更',
                            style: const TextStyle(color: AppColors.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: AppColors.muted),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // iPhoneアプリでは端末が鳴らすので、おやすみモードはいらない
          if (state.nativeAlarm?.supported ?? false)
            Text(
              state.alarmOn ? '画面を消しても、アプリを閉じても、この時刻に鳴ります' : 'アラームはオフです',
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
            )
          else
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: state.alarmOn ? onSleep : null,
                icon: const Icon(Icons.bedtime_outlined, size: 18),
                label: const Text('おやすみモードにする'),
              ),
            ),
        ],
      ),
    );
  }
}

/// 今日自分に届いた声。タップで聞ける。アラームの時刻には、一番新しい声で起こされる。
class _ReceivedVoices extends StatelessWidget {
  const _ReceivedVoices();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final voices = state.voicesForMe;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'あなたに届いた声（${voices.length}件）',
            style: const TextStyle(color: AppColors.accent, fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          const Text('アラームの時刻に、一番新しい声で起こします', style: TextStyle(color: AppColors.muted, fontSize: 12)),
          for (final v in voices.take(5))
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Avatar(v.from?.initial ?? '？', size: 32),
              title: Text('${v.from?.name ?? 'メンバー'}さんから'),
              subtitle: Text(
                '${v.at.hour}:${v.at.minute.toString().padLeft(2, '0')} · ${v.clip.seconds}秒',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              trailing: IconButton(
                tooltip: '聞く',
                icon: const Icon(Icons.play_circle_fill, color: AppColors.accent, size: 32),
                onPressed: () {
                  if (!state.playClip(v.clip)) showToast(context, 'この声はまだ読み込み中です');
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// トランシーバー：押しているあいだ話して、離すとグループ全員に届く。
/// iPhoneアプリでは、ロック中の相手のiPhoneからもそのまま流れる。
class _WalkieCard extends StatelessWidget {
  const _WalkieCard();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final last = state.talks.lastOrNull;
    final talking = state.talking;

    Future<void> down() async {
      if (!await state.startTalk() && context.mounted) {
        showToast(context, 'マイクが使えません。マイクの許可を確かめてください');
      }
    }

    Future<void> up() async {
      final sent = await state.endTalk();
      if (context.mounted) showToast(context, sent ? 'みんなに届けました' : '短すぎたので送りませんでした（1秒以上話してください）');
    }

    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'トランシーバー',
                  style: TextStyle(color: AppColors.accent, fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  talking ? '話しています…離すとみんなに届きます' : 'ボタンを押しているあいだ話せます。みんなのスマホからそのまま流れます',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
                if (last != null) ...[
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () {
                      final a = last.audio;
                      if (a != null) state.voice.play(a);
                    },
                    child: Row(
                      children: [
                        const Icon(Icons.play_circle_fill, color: AppColors.accent, size: 22),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '${state.talkerName(last)} · ${last.at.hour}:${last.at.minute.toString().padLeft(2, '0')} · ${last.seconds}秒',
                            style: const TextStyle(color: AppColors.text, fontSize: 13),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Semantics(
            button: true,
            label: '押しているあいだ話す',
            child: Listener(
              onPointerDown: (_) => down(),
              onPointerUp: (_) => up(),
              onPointerCancel: (_) => up(),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: talking ? AppColors.late : AppColors.accent,
                  boxShadow: [
                    BoxShadow(
                      color: (talking ? AppColors.late : AppColors.accent).withValues(alpha: 0.45),
                      blurRadius: talking ? 24 : 12,
                    ),
                  ],
                ),
                child: Icon(talking ? Icons.mic : Icons.mic_none, size: 34, color: AppColors.onAccent),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
