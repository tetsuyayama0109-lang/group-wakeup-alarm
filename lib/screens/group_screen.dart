import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/apple_auth.dart';
import '../auth/google_auth.dart';
import '../push/push.dart';
import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import '../widgets/time_wheel.dart';
import '../widgets/common.dart';
import '../widgets/feedback_sheet.dart';
import '../widgets/group_exit.dart';
import '../widgets/icon_sheet.dart';
import '../widgets/safety.dart';
import '../widgets/talk_button.dart';
import 'alarm_screen.dart';
import 'direct_walkie.dart';
import 'incoming_call_screen.dart';
import 'record_screen.dart';
import 'sleep_screen.dart';

/// ホーム：グループのみんなの起床状況。
class GroupScreen extends StatelessWidget {
  const GroupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    void open(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    bool isMe(Member m) => m.id == state.myId;
    final late = state.members.where((m) => m.status == WakeStatus.sleeping).length;
    int rank(Member m) => switch (m.status) {
      WakeStatus.sleeping => isMe(m) ? 1 : 0,
      WakeStatus.beforeAlarm => 2,
      WakeStatus.noRecord => 3,
      WakeStatus.awake => 4,
    };
    final ordered = [...state.members]..sort((a, b) => rank(a).compareTo(rank(b)));

    // 上のグループの色は、画面のいちばん上（時計や電池の出るところ）までつなげる
    final top = Color.lerp(coverColor(state.groupName), AppColors.background, 0.25)!;
    final rows = <Widget>[
      const _NotifyCard(),
      const _AccountCard(),
      if (state.voicesForMe.isNotEmpty) ...[const SizedBox(height: 12), const _ReceivedVoices()],
      const Padding(
        padding: EdgeInsets.only(top: 20, bottom: 6),
        child: Text('今朝のみんな', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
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
            onVoice: state.isBlocked(m.id) ? null : () => open(RecordScreen(memberId: m.id)),
            onCall: () => showDirectWalkie(context, m),
          ),
        const SizedBox(height: 8),
      ],
      const SizedBox(height: 8),
      if (state.hasMe)
        _AlarmCard(
          onSleep: () {
            // iPhoneでは、このタップのうちに音を鳴らせる状態にしておく
            state.voice.unlock();
            open(const SleepScreen());
          },
        ),
      const SizedBox(height: 12),
      const _WalkieCard(),
      if (state.backend != null) ...[const SizedBox(height: 12), const _ListenCard()],
      if (state.backend != null) ...[
        const SizedBox(height: 8),
        Center(child: FeedbackButton(send: state.sendFeedback)),
        const SizedBox(height: 16),
        const GroupExitButtons(),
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
    ];
    return Scaffold(
      backgroundColor: top,
      body: SafeArea(
        bottom: false,
        child: Material(
          color: AppColors.background,
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              _Header(top: top, late: late),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ホームの上：グループの色、今の時刻、何人起きたか。
class _Header extends StatelessWidget {
  const _Header({required this.top, required this.late});

  final Color top;
  final int late;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final total = state.members.length;
    final awake = state.awakeCount;
    final time = formatMinute(state.nowMinute);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, AppColors.background],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (state.groups != null)
                  Transform.translate(
                    offset: const Offset(-12, 0),
                    child: IconButton(
                      tooltip: 'グループの一覧に戻る',
                      onPressed: state.groups!.showList,
                      icon: const Icon(Icons.arrow_back, size: 26),
                    ),
                  ),
                const Spacer(),
                if (state.inviteCode != null)
                  TextButton.icon(
                    onPressed: () => _showInvite(context, state.groupName, state.inviteCode!),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.text,
                      textStyle: const TextStyle(fontFamily: 'NotoSansJP', fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    icon: const Icon(Icons.person_add_alt_1, size: 20),
                    label: const Text('招待する'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Semantics(
              label: '$time、$total人中$awake人が起きた${late > 0 ? '、$late人が寝坊中' : ''}',
              child: ExcludeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    GroupCover(
                      state.groupName,
                      size: 128,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: FittedBox(
                          child: Text(
                            time,
                            style: const TextStyle(
                              fontFamily: numberFont,
                              fontSize: 46,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -2,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            state.groupName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, height: 1.2),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '$total人中 $awake人が起きた',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                          if (late > 0)
                            Text(
                              '$late人が寝坊中',
                              style: const TextStyle(color: AppColors.late, fontSize: 14, fontWeight: FontWeight.w700),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // 曲の進み具合のように、起きた人の割合を出す
            ExcludeSemantics(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: total == 0 ? 0.0 : awake / total),
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: value,
                    minHeight: 4,
                    color: AppColors.text,
                    backgroundColor: const Color(0x4DFFFFFF),
                  ),
                ),
              ),
            ),
          ],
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
      WakeStatus.noRecord => '今日は記録なし · ${formatMinute(member.plannedMinute)}予定',
    };
    return member.voicesReceived > 0 && member.status != WakeStatus.awake ? '$base · 声${member.voicesReceived}件' : base;
  }

  @override
  Widget build(BuildContext context) {
    final awake = member.status == WakeStatus.awake;
    final noteColor = _late ? AppColors.late : AppColors.muted;
    final state = AppScope.of(context);
    final heard = member.id == state.myId ? null : state.sentVoiceHeard(member.id);
    // 曲のリストのように、枠をつけずに並べる
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          Row(
            children: [
              if (member.id == state.myId)
                _MyAvatar(member: member, dim: !awake, ringed: _late)
              else
                Avatar(member.initial, icon: member.icon, size: 48, dim: !awake, ringed: _late),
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
                        fontWeight: _late ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                    if (state.isBlocked(member.id))
                      const Text('ブロック中', style: TextStyle(color: AppColors.danger, fontSize: 12))
                    else if (heard != null)
                      Text(
                        heard ? 'あなたの声を聞きました' : 'あなたの声はまだ聞いていません',
                        style: TextStyle(color: heard ? AppColors.accent : AppColors.muted, fontSize: 12),
                      ),
                  ],
                ),
              ),
              if (onWake != null && !awake)
                FilledButton(onPressed: onWake, child: const Text('起きた！'))
              else if (awake)
                const Icon(Icons.check_circle, color: AppColors.accent, size: 24, semanticLabel: '起きた'),
              if (member.id != state.myId) SafetyMenu(userId: member.id, name: member.name),
            ],
          ),
          // ほかのメンバーには、いつでも声を送れる・その人だけにトランシーバーで話せる（寝坊中の人は目立たせる）
          if (onVoice != null) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                const SizedBox(width: 60),
                Expanded(
                  child: _late
                      ? FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(44, 38),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: onVoice,
                          icon: const Icon(Icons.mic_none, size: 18),
                          label: const FittedBox(fit: BoxFit.scaleDown, child: Text('声を送る', maxLines: 1)),
                        )
                      : OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 38),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: onVoice,
                          icon: const Icon(Icons.mic_none, size: 18),
                          label: const FittedBox(fit: BoxFit.scaleDown, child: Text('声を送る', maxLines: 1)),
                        ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: onCall,
                    icon: const Icon(Icons.settings_voice_outlined, size: 18),
                    label: const FittedBox(fit: BoxFit.scaleDown, child: Text('トランシーバー', maxLines: 1)),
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

/// 自分のアイコン。押すと変えられる（えんぴつの印つき）。
class _MyAvatar extends StatelessWidget {
  const _MyAvatar({required this.member, required this.dim, required this.ringed});

  final Member member;
  final bool dim;
  final bool ringed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'アイコンを変える',
      onTap: () => showIconSheet(context),
      excludeSemantics: true,
      child: InkWell(
        key: const ValueKey('my-icon'),
        customBorder: const CircleBorder(),
        onTap: () => showIconSheet(context),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Avatar(member.initial, icon: member.icon, size: 48, dim: dim, ringed: ringed),
            const Positioned(
              right: -3,
              bottom: -3,
              child: CircleAvatar(
                radius: 10,
                backgroundColor: AppColors.text,
                child: Icon(Icons.edit, size: 12, color: AppColors.onAccent),
              ),
            ),
          ],
        ),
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

    final native = state.nativeAlarm?.supported ?? false;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.alarm),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  button: true,
                  label: 'アラームの時刻を変える',
                  child: InkWell(
                    onTap: pick,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Text(
                            formatMinute(minute),
                            style: TextStyle(
                              fontFamily: numberFont,
                              fontSize: 36,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -1,
                              height: 1.1,
                              color: state.alarmOn ? AppColors.text : AppColors.muted,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(Icons.edit, size: 16, color: AppColors.muted),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Switch(
                value: state.alarmOn,
                onChanged: (on) {
                  state.setAlarmOn(on);
                  showToast(context, on ? 'このグループのアラームをオンにしました' : 'このグループのアラームをオフにしました');
                },
                activeThumbColor: AppColors.text,
                activeTrackColor: AppColors.accent,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: pick,
                  icon: const Icon(Icons.schedule, size: 18),
                  label: const FittedBox(fit: BoxFit.scaleDown, child: Text('時刻を設定', maxLines: 1)),
                ),
              ),
              // iPhoneアプリでは端末が鳴らすので、おやすみモードはいらない
              if (!native) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: state.alarmOn ? onSleep : null,
                    icon: const Icon(Icons.bedtime_outlined, size: 18),
                    label: const FittedBox(fit: BoxFit.scaleDown, child: Text('おやすみモード', maxLines: 1)),
                  ),
                ),
              ],
            ],
          ),
          if (native)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                state.alarmOn ? '画面を消しても、アプリを閉じても、この時刻に鳴ります' : 'アラームはオフです',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
          if (state.alarmOnElsewhere)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'ほかのグループのアラームがオンです。ここでオンにすると、そちらはオフになります（オンにできるのは1つだけ）',
                style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.5),
              ),
            ),
          const SizedBox(height: 4),
          InkWell(
            onTap: pickForGroup,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
              child: Row(
                children: [
                  const Icon(Icons.groups_outlined, size: 18, color: AppColors.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      groupWake == null
                          ? 'みんなの起きる時刻を決める'
                          : 'みんなの起きる時刻 ${formatMinute(groupWake.minute)}（${groupWake.byName.isEmpty ? 'メンバー' : groupWake.byName}さんが決定）',
                      style: const TextStyle(color: AppColors.text, fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: AppColors.muted, size: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 今日自分に届いた声。タップで聞ける。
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
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 2),
          const Text('今朝メンバーから届いた声です。「聞く」でもう一度聞けます', style: TextStyle(color: AppColors.muted, fontSize: 12)),
          for (final v in voices.take(5))
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Avatar(v.from?.initial ?? '？', icon: v.from?.icon, size: 32),
              title: Text('${v.from?.name ?? 'メンバー'}さんから'),
              subtitle: Text(
                '${v.at.hour}:${v.at.minute.toString().padLeft(2, '0')} · ${v.clip.seconds}秒',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              // 行のどこを押しても聞ける。ボタンは文字つきで、見落とさないようにする
              onTap: () {
                if (state.playClip(v.clip)) {
                  state.markVoiceHeard(v.id);
                } else {
                  showToast(context, 'この声はまだ読み込み中です');
                }
              },
              trailing: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  minimumSize: const Size(0, 36),
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 20),
                label: const Text(
                  '聞く',
                  style: TextStyle(fontFamily: 'NotoSansJP', fontWeight: FontWeight.w700),
                ),
                onPressed: () {
                  if (state.playClip(v.clip)) {
                    state.markVoiceHeard(v.id);
                  } else {
                    showToast(context, 'この声はまだ読み込み中です');
                  }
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
/// 声の受け取り：届いた声・トランシーバーを、開いているときに流すかどうか。
class _ListenCard extends StatelessWidget {
  const _ListenCard();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    Widget row(IconData icon, String title, bool on, ValueChanged<bool> set) => Row(
      children: [
        Icon(icon, size: 20, color: on ? AppColors.accent : AppColors.muted),
        const SizedBox(width: 10),
        Expanded(child: Text(title, style: const TextStyle(fontSize: 14))),
        Switch(
          value: on,
          onChanged: set,
          activeThumbColor: AppColors.text,
          activeTrackColor: AppColors.accent,
        ),
      ],
    );
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('このグループの声の受け取り', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          row(Icons.chat_bubble_outline, '届いた声のメッセージを流す', state.playVoices, (v) {
            state.setPlayVoices(v);
            showToast(context, v ? '届いた声を、すぐ流します' : '届いた声は流さず、お知らせだけ出します');
          }),
          row(Icons.settings_voice_outlined, 'トランシーバーの声を流す', state.playTalks, (v) {
            state.setPlayTalks(v);
            showToast(context, v ? 'トランシーバーの声を流します' : 'トランシーバーの声は流しません');
          }),
          Text(
            'グループごとに決められます。オフにすると、アプリを開いていても音は出ません。届いた声は、ホームの「あなたに届いた声」からあとで聞けます。目覚ましの音は鳴ります'
            '${state.walkie?.supported ?? false ? '。画面を消していても流れ、ロック画面の「話す」ボタンで話し返せます。届いた声のメッセージは、起きる時刻の8時間前から起きる時刻までは、流さずお知らせだけにします' : ''}',
            style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _WalkieCard extends StatelessWidget {
  const _WalkieCard();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final last = state.lastTalk;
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
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 2),
                Text(talkHint(state), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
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
          const TalkButton(),
        ],
      ),
    );
  }
}

/// 友だちを招待する：LINEなどで送るか、コードをコピーする。
Future<void> _showInvite(BuildContext context, String groupName, String code) {
  final link = 'https://group-wakeup.web.app/?code=$code';
  final text = 'WAKEのグループ「$groupName」に招待します。\n下のリンクを開いて、名前を入れたら参加できます（招待コード $code）\n$link';
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.sheet,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('友だちを招待', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('リンクを送ると、相手は名前を入れるだけで参加できます', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 16),
            Center(
              child: Text(
                code,
                style: const TextStyle(
                  fontFamily: numberFont,
                  fontSize: 34,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 4,
                  color: AppColors.accent,
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () async {
                try {
                  await SharePlus.instance.share(ShareParams(text: text));
                } catch (_) {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (sheet.mounted) showToast(sheet, '招待の文章をコピーしました。LINEなどに貼り付けてください');
                }
              },
              icon: const Icon(Icons.ios_share, size: 18),
              label: const Text('LINEなどで送る'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: text));
                showToast(sheet, '招待の文章をコピーしました');
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('文章をコピー'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Web版：通知をオンにする案内。オンになっているときや、使えない環境では出さない。
class _NotifyCard extends StatefulWidget {
  const _NotifyCard();

  @override
  State<_NotifyCard> createState() => _NotifyCardState();
}

class _NotifyCardState extends State<_NotifyCard> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final uid = state.backend?.uid;
    if (uid == null) return const SizedBox.shrink();
    final String text;
    Widget? button;
    if (Push.webCanAsk) {
      text = 'アプリを閉じていても、声やチャット、トランシーバーが届いたらお知らせします';
      button = FilledButton(
        onPressed: _busy
            ? null
            : () async {
                setState(() => _busy = true);
                final ok = await Push.enableWeb(uid);
                if (!context.mounted) return;
                setState(() => _busy = false);
                showToast(context, ok ? '通知をオンにしました' : '通知が許可されませんでした。設定から許可できます');
              },
        child: const Text('通知をオンにする'),
      );
    } else if (Push.webNeedsInstall) {
      text = '通知を受け取るには、Safariの共有ボタンから「ホーム画面に追加」を選び、ホーム画面のWAKEから開いてください';
    } else {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            const Icon(Icons.notifications_active_outlined, color: AppColors.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text, style: const TextStyle(color: AppColors.text, fontSize: 13, height: 1.5)),
            ),
            if (button != null) ...[const SizedBox(width: 8), button],
          ],
        ),
      ),
    );
  }
}

/// アカウント（Apple・Google）とつなぐ案内。つないだら出さない。
class _AccountCard extends StatefulWidget {
  const _AccountCard();

  @override
  State<_AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<_AccountCard> {
  bool _busy = false;

  Future<void> _run(Future<String> Function() link) async {
    setState(() => _busy = true);
    final msg = await link();
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.backend == null || GoogleAuth.linked || AppleAuth.linked) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.account_circle_outlined, color: AppColors.accent),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'アカウントをつないでおくと、ログインが切れても、別のスマホからでも、元のグループに戻れます。iPhoneでは、しばらく開かないと切れることがあります',
                    style: TextStyle(color: AppColors.text, fontSize: 13, height: 1.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (AppleAuth.available)
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: appleButtonStyle,
                      onPressed: _busy ? null : () => _run(AppleAuth.link),
                      icon: const Icon(Icons.apple, size: 20),
                      label: const Text('Apple'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : () => _run(GoogleAuth.link),
                      icon: const Icon(Icons.login, size: 18),
                      label: const Text('Google'),
                    ),
                  ),
                ],
              )
            else
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _run(GoogleAuth.link),
                  icon: const Icon(Icons.login, size: 18),
                  label: const Text('Googleとつなぐ'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
