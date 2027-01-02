import 'dart:async';

import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../audio/builtin_sounds.dart';
import '../audio/native_alarm.dart';
import '../audio/walkie.dart';
import '../calls/call_service.dart';
import '../calls/live_talk.dart';
import '../audio/voice_io.dart';
import '../data/group_backend.dart';
import 'models.dart';

/// アプリ全体の状態。
///
/// [AppState.new] は仮データのデモ。[AppState.live] はサーバー（Firestore など）と同期する。
/// 同期中は見本のデータを一切入れない（録音・記録・せかいの朝クラブは、実際のものだけ）。
class AppState extends ChangeNotifier {
  AppState({DateTime? now, VoiceIO? voice})
    : _fixedNow = now ?? DateTime(2026, 12, 20, 7, 12),
      backend = null,
      nativeAlarm = null,
      walkie = null,
      myId = 'me',
      voice = voice ?? DeviceVoiceIO() {
    _seed();
  }

  AppState.live(GroupBackend server, {DateTime? now, VoiceIO? voice, NativeAlarm? nativeAlarm, Walkie? walkie})
    : _fixedNow = now,
      backend = server,
      nativeAlarm = nativeAlarm ?? const NativeAlarm(),
      walkie = walkie,
      myId = server.uid,
      groupName = server.groupName,
      voice = voice ?? DeviceVoiceIO() {
    groupClipId = '';
    _subs.add(server.members().listen(_onMembers));
    // 読めなくても文字のアイコンが出るので、失敗は知らせない
    _subs.add(server.icons().listen(_onIcons, onError: (Object _) {}));
    _subs.add(
      server.blockedUsers().listen((b) {
        _blocked = b;
        notifyListeners();
      }),
    );
    _subs.add(
      server.worldRulesAgreed().listen((a) {
        worldRulesAgreed = a;
        notifyListeners();
      }),
    );
    _watchWorld();
    _subs.add(
      server.wakeLogs().listen((logs) {
        _wakeLogs = logs;
        notifyListeners();
      }),
    );
    // 時刻が進むと「寝坊中」などが変わるので、15秒ごとに見直す。
    _ticker = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_lastRemote != null) _onMembers(_lastRemote!);
    });
    // 届いてから24時間たった声やトランシーバーの録音は消す（開いたときと、1時間ごと）
    _cleanup();
    _cleanupTimer = Timer.periodic(const Duration(hours: 1), (_) => _cleanup());
    _subs.add(server.messages().listen(_onMessages));
    _subs.add(server.clips().listen(_onClips));
    _subs.add(
      server.groupClipId().listen((id) {
        if (id != null) {
          groupClipId = id;
          notifyListeners();
        }
      }),
    );
    _subs.add(server.talks().listen(_onTalks));
    _subs.add(server.directTalks().listen(_onDirectTalks));
    final w = walkie;
    if (w != null && w.supported) {
      _subs.add(w.tokens.listen((t) => _send((b) => b.savePttToken(t))));
      _subs.add(w.talks.listen(playNativeTalk));
      _subs.add(w.transmits.listen((t) => onTransmit(t.on)));
      w.join(server.groupId, server.groupName).then((_) async {
        // 前に開いたときの「〇〇さんに返事」が残っていると、全員に届くのに1人だけに見えてしまう
        await w.showReplyTo(null);
        await w.flushPending();
      });
    }
    _subs.add(
      server.groupWake().listen((w) {
        groupWake = w;
        _maybeApplyGroupWake();
        notifyListeners();
      }),
    );
    _subs.add(
      server.voicesFromMe().listen((v) {
        _voicesFromMe = v;
        notifyListeners();
      }),
    );
    _subs.add(
      server.voicesToMe().listen((v) {
        // 「あと5分」で待っている間に新しい声が届いたら、待たずにすぐその声で鳴らす
        final before = {for (final x in _voicesToMe) '${x.from}|${x.clipId}'};
        final arrived = v.any((x) => !before.contains('${x.from}|${x.clipId}'));
        final snoozing = _snoozeAt;
        if (playVoices && arrived && snoozing != null && this.now.isBefore(snoozing)) _snoozeAt = this.now;
        _voicesToMe = v;
        _voicesReceived = true;
        _autoPlayVoices();
        notifyListeners();
      }),
    );
    _subs.add(server.mySettings().listen(_onSettings));
    _subs.add(server.groupOwner().listen(_onGroupOwner));
  }

  // ---- 人のアイコン ----

  Map<String, MemberIcon> _icons = const {};

  void _onIcons(Map<String, MemberIcon> icons) {
    _icons = icons;
    for (final m in members) {
      m.icon = icons[m.id];
    }
    notifyListeners();
  }

  /// 自分のアイコンを変える。null なら文字のアイコンに戻す。できなければ、画面に出す一言を返す。
  Future<String?> setMyIcon(MemberIcon? icon) async {
    try {
      // 通信が切れていると返事が来ないので、待つのは20秒まで
      await backend?.setIcon(icon).timeout(const Duration(seconds: 20));
    } catch (_) {
      return 'アイコンを保存できませんでした。通信を確かめて、もう一度お試しください';
    }
    _onIcons({
      for (final e in _icons.entries)
        if (e.key != myId) e.key: e.value,
      myId: ?icon,
    });
    return null;
  }

  // ---- グループを抜ける・削除する ----

  String? _groupOwnerId;
  bool _exiting = false;

  /// このグループを削除できるか（作った人だけ。作った人が抜けたら、次に入った人）。
  bool get canDeleteGroup => backend != null && _groupOwnerId == myId;

  void _onGroupOwner(String? id) {
    if (id == null) {
      // 自分で抜けている途中なら、終わったところで閉じる
      if (!_exiting) _closeGroup('「$groupName」は削除されたか、抜けたため、一覧に戻りました');
      return;
    }
    _groupOwnerId = id;
    notifyListeners();
  }

  /// グループを抜ける。できなければ、画面に出す一言を返す。
  Future<String?> leaveGroup() =>
      _exit((b) => b.leaveGroup(_remoteMyName ?? 'メンバー'), '「$groupName」を抜けました');

  /// グループを全員分削除する。できなければ、画面に出す一言を返す。
  Future<String?> deleteGroup() => _exit((b) => b.deleteGroup(), '「$groupName」を削除しました');

  Future<String?> _exit(Future<void> Function(GroupBackend b) run, String done) async {
    final b = backend;
    if (b == null || _exiting) return null;
    _exiting = true;
    try {
      await run(b);
    } catch (_) {
      _exiting = false;
      return 'うまくいきませんでした。通信を確かめて、もう一度お試しください';
    }
    _closeGroup(done);
    return null;
  }

  void _closeGroup(String notice) {
    // このグループの時刻で入れてある端末のアラームを消す（ほかのグループのものは残す）
    if (!alarmOnElsewhere) nativeAlarm?.cancel();
    groups?.onClosed?.call(notice);
  }

  // ---- 声の受け取りとアラームの設定（グループごと） ----

  /// このグループの「声のメッセージ」を、開いているときに自動で流すか。オフならお知らせだけ。
  bool playVoices = true;

  /// このグループのトランシーバーの声を流すか。オフなら流さず、リアルタイムの呼びかけにも出ない。
  bool playTalks = true;

  /// アラームがオンのグループ（オンにできるのは1つだけ）。null はどのグループもオフ。
  String? alarmGroupId;

  /// 設定をサーバーから一度でも受け取ったか（受け取るまでは端末のアラームを触らない）。
  bool _settingsLoaded = false;

  void _onSettings(MySettings s) {
    final g = backend?.groupId;
    playVoices = !s.mutedVoices.contains(g);
    playTalks = !s.mutedTalks.contains(g);
    _live?.setListening(playTalks);
    if (!playTalks) _dropQueued(talk: true);
    if (!playVoices) _dropQueued(talk: false);
    alarmGroupId = s.alarmGroupId;
    _settingsLoaded = true;
    notifyListeners();
  }

  void setPlayVoices(bool on) {
    playVoices = on;
    if (!on) _dropQueued(talk: false);
    _send((b) => b.setPlayVoices(on));
    notifyListeners();
  }

  void setPlayTalks(bool on) {
    playTalks = on;
    _live?.setListening(on);
    if (!on) _dropQueued(talk: true);
    _send((b) => b.setPlayTalks(on));
    notifyListeners();
  }

  /// アラームが鳴る時刻（0:00からの分）。
  int get alarmMinute => hasMe ? me.plannedMinute : 0;

  /// ほかのグループのアラームがオンになっているか（このグループはオフ）。
  bool get alarmOnElsewhere {
    final b = backend, id = alarmGroupId;
    return b != null && id != null && id != b.groupId;
  }

  // ---- 届いた声を順番に流す ----
  // 録音で届いた声（トランシーバー・声のメッセージ）は、途中で止めずに1人分を最後まで流してから次を流す。

  final _queue = <({Uint8List wav, bool talk})>[];
  ({Uint8List wav, bool talk})? _playing;
  Timer? _playingTimer;

  /// 流す順番に加える。何も流れていなければ、すぐ流す。
  void _enqueue(Uint8List wav, {required bool talk}) {
    _queue.add((wav: wav, talk: talk));
    _playNext();
  }

  void _playNext() {
    if (_playing != null || _alarmRinging || _callRinging || _queue.isEmpty) return;
    final next = _queue.removeAt(0);
    _playing = next;
    voice.play(next.wav);
    // 流し終わるころに次へ（少し間をあける）
    _playingTimer = Timer(wavDuration(next.wav) + const Duration(milliseconds: 400), () {
      _playing = null;
      _playingTimer = null;
      _playNext();
    });
  }

  /// 流している声を止める（次の声は流さない）。
  void _stopQueue() {
    _playingTimer?.cancel();
    _playingTimer = null;
    _playing = null;
  }

  /// オフにした種類の声を、順番待ちから外す。いま流れていれば止める。
  void _dropQueued({required bool talk}) {
    _queue.removeWhere((x) => x.talk == talk);
    if (_playing?.talk == talk) {
      _stopQueue();
      voice.stopPlayback();
      _playNext();
    }
  }

  /// 順番待ちの声の数（流しているものを含む）。
  @visibleForTesting
  int get queuedVoices => _queue.length + (_playing == null ? 0 : 1);

  // ---- 届いた声をすぐ流す ----

  final Set<String> _playedVoices = {};
  bool _voicesLoaded = false;
  bool _voicesReceived = false;

  /// アラームが鳴っている画面では、そちらが鳴らすのでここでは流さない。
  /// 鳴っている間に届いたトランシーバーの声は待たせておき、止めたあとに順番に流す。
  bool get alarmRinging => _alarmRinging;
  bool _alarmRinging = false;
  set alarmRinging(bool on) {
    _alarmRinging = on;
    if (on) {
      _holdQueue();
    } else {
      _playNext();
    }
  }

  /// アラームや着信の音に替わる。流していた声は、あとで最初から流し直す
  void _holdQueue() {
    final cut = _playing;
    _stopQueue();
    if (cut != null) _queue.insert(0, cut);
  }

  /// 着信画面が出ている間、着信音をくり返す（アラームが鳴っていれば、アラームの音を優先する）。
  bool get callRinging => _callRinging;
  bool _callRinging = false;
  set callRinging(bool on) {
    if (on == _callRinging) return;
    _callRinging = on;
    if (on) {
      _holdQueue();
      if (!_alarmRinging) voice.play(_ringtone, loop: true);
    } else if (!_alarmRinging) {
      voice.stopPlayback();
      _playNext();
    }
  }

  static final _ringtone = ringtoneWav();

  /// 開いている間に届いた声（声を送る）を、すぐ1回流す。録音の読み込みが後から来ても流す。
  void _autoPlayVoices() {
    if (backend == null) return;
    for (final v in _voicesToMe) {
      final key = '${v.from}|${v.clipId}|${v.at.millisecondsSinceEpoch}';
      if (!_voicesLoaded) {
        _playedVoices.add(key);
        continue;
      }
      if (_playedVoices.contains(key)) continue;
      final c = clips.where((c) => c.id == v.clipId).firstOrNull;
      if (c == null || c.audio == null) continue; // 録音がまだ届いていない。届いたらもう一度ここに来る
      _playedVoices.add(key);
      if (isBlocked(v.from)) continue;
      // 自動で流さない設定：音は出さず、届いたお知らせだけ出す（ライブラリ・ホームからあとで聞ける）
      if (!playVoices) {
        _incomingVoice.add(v.from);
        continue;
      }
      // アラームが鳴っている最中・「あと5分」で待っている間は、アラーム画面で1回流してから元の音に戻す
      final snoozing = _snoozeAt != null;
      if (alarmRinging || snoozing) {
        _ringVoice = (clip: c, from: members.where((m) => m.id == v.from).firstOrNull, voiceId: v.id);
        continue;
      }
      _afterNative(
        'v:${v.id}',
        ok: () => playVoices && !isBlocked(v.from),
        play: () {
          _enqueue(c.audio!, talk: false);
          markVoiceHeard(v.id);
        },
      );
      _incomingVoice.add(v.from);
    }
    // 最初の一覧（開いたときにすでにあった声）は流さない。録音の読み込みを待ってから「読み込み済み」にする
    if (!_voicesLoaded && _remoteClipsLoaded && _voicesReceived) _voicesLoaded = true;
  }

  final _incomingVoice = StreamController<String>.broadcast();

  /// 開いている間に届いて、すぐ流した声（送ってくれた人）。
  Stream<String> get incomingVoice => _incomingVoice.stream;

  /// 録音と再生。
  final VoiceIO voice;

  /// 本物の音声通話。本番だけ（デモでは null）。
  CallService? calls;

  /// リアルタイムのトランシーバー。本番だけ（デモ・テストでは null）。
  LiveTalk? get live => _live;
  LiveTalk? _live;
  set live(LiveTalk? v) {
    _live?.speaking.removeListener(_onSpeaking);
    _live = v;
    v?.setListening(playTalks);
    v?.speaking.addListener(_onSpeaking);
    // つながった人数が変わったら、話している人の画面を更新する
    v?.connected.addListener(notifyListeners);
  }

  void _onSpeaking() {
    _noteConversation();
    notifyListeners();
  }

  // ---- トランシーバーでの会話（2人ともオン） ----

  /// いま会話している相手（相手の声が流れていて、自分もその人に話している）。いなければ null。
  String? get talkPartner {
    final who = live?.speaking.value;
    return who != null && talking && (talkingTo == null || talkingTo == who) ? who : null;
  }

  /// 最後に会話していた相手と、相手が話すのをやめた時刻（まだ話していれば null）。
  String? _lastPartner;
  DateTime? _partnerLeftAt;

  void _noteConversation() {
    final p = talkPartner;
    if (p != null) {
      _lastPartner = p;
      _partnerLeftAt = null;
    } else if (_lastPartner != null) {
      _partnerLeftAt ??= now;
    }
  }

  /// [from] からの電話に、着信画面を出さずにそのまま出るか（会話中に相手が電話に切り替えたとき）。
  /// 自分のマイクがその人だけに向けてオンのままで、ついさっきまで会話していたときに限る。
  bool canSwitchToCall(String from) {
    if (!talking || _lastPartner != from) return false;
    final to = _targets(talkingTo);
    if (to.length != 1 || to.single != from) return false;
    final left = _partnerLeftAt;
    return left == null || now.difference(left) < const Duration(seconds: 20);
  }

  /// 話している声が、いまリアルタイムで届いている人数。
  int get liveListeners => _live?.connected.value.length ?? 0;

  /// 端末の本物のアラーム（iPhoneのAlarmKit）。デモでは使わない。
  final NativeAlarm? nativeAlarm;
  String? _nativeAlarmKey;

  @override
  void notifyListeners() {
    super.notifyListeners();
    _syncNativeAlarm();
  }

  /// 起きる時刻・オンオフ・鳴らす声が変わったら、端末のアラームを入れ直す。
  /// 画面を消していても、アプリを閉じていても、この時刻に端末が鳴らす。
  void _syncNativeAlarm() {
    final n = nativeAlarm;
    if (n == null || !n.supported || !hasMe) return;
    // 設定を受け取るまでと、ほかのグループのアラームがオンのときは触らない（そちらのグループが入れる）
    if (backend != null && (!_settingsLoaded || alarmOnElsewhere)) return;
    final v = alarmVoice;
    final key = alarmOn ? '$alarmMinute|${v.clip.id}|${v.clip.audio?.length ?? 0}|${v.from?.name}' : 'off';
    if (key == _nativeAlarmKey) return;
    _nativeAlarmKey = key;
    if (!alarmOn) {
      n.cancel();
      return;
    }
    final from = v.from;
    n.schedule(
      minute: alarmMinute,
      title: from != null ? '${from.name}さんの声で起きる時間です' : '起きる時間です',
      wav: v.clip.audio,
    );
  }

  /// 複数のグループの切り替え・追加。本番だけ（デモでは null）。
  GroupActions? groups;
  Timer? _ticker;
  List<RemoteMember>? _lastRemote;
  List<RemoteVoice> _voicesToMe = const [];
  List<RemoteVoice> _voicesFromMe = const [];
  List<WakeLog> _wakeLogs = const [];

  DateTime? _fixedNow;

  /// テスト用：時計を進める。
  @visibleForTesting
  set debugNow(DateTime t) => _fixedNow = t;
  final GroupBackend? backend;
  final String myId;
  String groupName = '朝活チーム';
  final List<StreamSubscription<Object?>> _subs = [];

  /// 同期中にサーバーから届いた最後のエラー。
  Object? lastError;

  void clearError() {
    lastError = null;
    notifyListeners();
  }

  DateTime get now => _fixedNow ?? DateTime.now();
  String? get inviteCode => backend?.inviteCode;

  final List<Member> members = [];
  final List<VoiceClip> clips = [];
  final List<ChatMessage> _allChat = [];

  /// グループのチャット。ブロックした人と、自分が通報したメッセージは出さない。
  List<ChatMessage> get chat => [
    for (final m in _allChat)
      if (!_hiddenChat.contains(m.id) && (m.kind == ChatKind.system || !isBlocked(m.from))) m,
  ];
  final Set<String> _hiddenChat = {};
  List<WorldPost> _worldPosts = [];
  final Set<String> _hiddenWorld = {};

  /// ブロックした人（ユーザーIDと、ブロックしたときの名前）。
  Map<String, String> _blocked = {};
  bool isBlocked(String? id) => _blocked.containsKey(id);
  StreamSubscription<List<WorldPost>>? _worldSub;
  bool _worldHourChosen = false;

  /// せかいの朝クラブの読み込みや投稿で起きたエラー（表示用）。
  String? worldError;

  late String groupClipId;
  int worldHour = 6;
  int _clipSeq = 0;

  int get nowMinute => now.hour * 60 + now.minute;
  bool get hasMe => members.any((m) => m.id == myId);
  Member get me => members.firstWhere((m) => m.id == myId);
  List<Member> get others => members.where((m) => m.id != myId).toList();

  /// グループの目覚まし音。録音がまだ1件もなければ電子音（音声データなし）。
  /// グループの目覚まし音。選ばれていなければ標準の「電子音」。
  /// （以前は録音の1件目を使っていたが、ほかの人あての声が鳴ってしまうので使わない）
  VoiceClip get groupClip =>
      clips.where((c) => c.id == groupClipId).firstOrNull ?? builtinClip(groupClipId) ?? builtinClip(defaultSoundId)!;

  /// 標準のアラーム音を、録音と同じ形で扱う。
  VoiceClip? builtinClip(String id) {
    final b = builtinSound(id);
    if (b == null) return null;
    return _builtinClips[id] ??= VoiceClip(id: b.id, title: b.title, seconds: b.seconds, by: 'アプリ', audio: b.wav());
  }

  final _builtinClips = <String, VoiceClip>{};
  List<VoiceClip> get builtinClips => [for (final b in builtinSounds) builtinClip(b.id)!];

  /// せかいの朝クラブが見本（デモ）か。
  bool get worldIsSample => backend == null;
  int get awakeCount => members.where((m) => m.status == WakeStatus.awake).length;

  /// 通知から開いた直後など、メンバーをまだ読み込んでいない間は「メンバー」として出す。
  Member member(String id) => members.firstWhere(
    (m) => m.id == id,
    orElse: () => Member(id: id, name: 'メンバー', plannedMinute: 0, status: WakeStatus.noRecord),
  );
  VoiceClip clip(String id) => clips.where((c) => c.id == id).firstOrNull ?? builtinClip(id)!;

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _ticker?.cancel();
    _stopQueue();
    _worldSub?.cancel();
    _incoming.close();
    _talkLimit?.cancel();
    _live?.speaking.removeListener(_onSpeaking);
    for (final t in _talkWaits) {
      t.cancel();
    }
    _cleanupTimer?.cancel();
    _autoSent.close();
    _incomingDirect.close();
    _incomingVoice.close();
    super.dispose();
  }

  // ---- サーバーとの同期 ----

  void _onMembers(List<RemoteMember> remote) {
    _lastRemote = remote;
    members
      ..clear()
      ..addAll([
        for (final r in remote)
          () {
            final woke = wokeThisMorning(r.wokeAt, now, r.plannedMinute) ? r.wokeAt! : null;
            final wokeMinute = woke == null ? null : woke.hour * 60 + woke.minute;
            if (r.id == myId) {
              _remoteMyName = r.name;
              _myGroupWakeSeen = r.groupWakeSeen;
            }
            return Member(
              id: r.id,
              name: r.id == myId ? 'あなた' : r.name,
              plannedMinute: r.plannedMinute,
              wokeMinute: wokeMinute,
              voicesReceived: r.voicesReceived,
              icon: _icons[r.id],
              status: wokeMinute != null ? WakeStatus.awake : notAwakeStatus(nowMinute, r.plannedMinute),
            );
          }(),
      ]);
    // 自分を先頭に
    members.sort((a, b) => a.id == myId ? -1 : (b.id == myId ? 1 : 0));
    _mergeClips();
    _maybeApplyGroupWake();
  }

  // ---- トランシーバー ----

  /// iPhoneのトランシーバー（ロック中でも声が流れる）。iPhone以外では null か、何もしない。
  final Walkie? walkie;

  /// 最近のトランシーバーの声（古い順）。
  List<Talk> talks = const [];
  final Set<String> _heardTalks = {};
  bool _talksLoaded = false;

  /// 個人あての声（自分あて・自分から、古い順）。
  List<Talk> directTalks = const [];
  bool _directLoaded = false;

  /// 今、話している（録音中）。
  bool talking = false;

  /// 今話している相手。グループ全員あてなら null。
  String? talkingTo;

  Timer? _talkLimit;

  /// 1回に話せる長さ（秒）。過ぎたら自動で送る。
  static const maxTalkSeconds = 30;

  /// 自動で送ったとき（30秒を過ぎた）に知らせる。
  final _autoSent = StreamController<bool>.broadcast();
  Stream<bool> get talkAutoSent => _autoSent.stream;

  /// 開いている間に届いた、自分あての声。
  final _incomingDirect = StreamController<Talk>.broadcast();
  Stream<Talk> get incomingDirect => _incomingDirect.stream;

  /// ある人とのやりとり（古い順）。
  List<Talk> talksWith(String memberId) => [
    for (final t in directTalks)
      if (t.from == memberId || t.to == memberId) t,
  ];

  /// グループのトランシーバーで、いちばん新しい声（ブロックした人の声は出さない）。
  Talk? get lastTalk => talks.where((t) => !isBlocked(t.from)).lastOrNull;

  void _onDirectTalks(List<Talk> t) {
    directTalks = t;
    for (final x in t) {
      if (_heardTalks.add(x.id) &&
          _directLoaded &&
          x.from != myId &&
          !isBlocked(x.from) &&
          !(live?.heardLiveRecently(x.from) ?? false)) {
        _playTalk(x, 'd:${x.id}');
        if (x.to == myId) _incomingDirect.add(x);
      }
    }
    _directLoaded = true;
    notifyListeners();
  }

  void _onTalks(List<Talk> t) {
    talks = t;
    // アプリを開いたときに残っていた声は鳴らさない。開いている間に届いた、ほかの人の声だけ流す。
    for (final x in t) {
      if (_heardTalks.add(x.id) &&
          _talksLoaded &&
          x.from != myId &&
          !isBlocked(x.from) &&
          !(live?.heardLiveRecently(x.from) ?? false)) {
        _playTalk(x, x.id);
      }
    }
    _talksLoaded = true;
    notifyListeners();
  }

  /// 端末（iPhoneのトランシーバー）かアプリの、どちらかが流すことにした声。二重に流さないための目印。
  final Set<String> _claimedTalks = {};
  final Set<Timer> _talkWaits = {};

  /// 開いている間に届いた声を流す。iPhoneアプリでは端末が流すので少し待ち、
  /// 来なければ（通知が届かない・許可がないなど）Web版と同じようにアプリが流す。
  void _playTalk(Talk x, String key) {
    final a = x.audio;
    if (a == null) return;
    _afterNative(
      key,
      ok: () => playTalks && !isBlocked(x.from) && !(live?.heardLiveRecently(x.from) ?? false),
      play: () => _enqueue(a, talk: true),
    );
  }

  /// 声を流す。iPhoneアプリでは、端末が先に流したら何もしない。
  void _afterNative(String key, {required bool Function() ok, required VoidCallback play}) {
    if (!(walkie?.supported ?? false)) {
      if (ok()) play();
      return;
    }
    late final Timer wait;
    wait = Timer(nativeTalkWait, () {
      _talkWaits.remove(wait);
      // 画面が出ていないときは、音を使えるのは端末が合図をくれたときだけ（playNativeTalk）
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
      if (ok() && _claimedTalks.add(key)) play();
    });
    _talkWaits.add(wait);
  }

  /// iPhoneの端末が声を流し始めるのを待つ時間。
  static const nativeTalkWait = Duration(seconds: 3);

  /// iPhoneでロック中などに届いた声を読み込んで流す。
  Future<void> playNativeTalk(({String groupId, String talkId}) t) async {
    final b = backend;
    try {
      if (b == null || t.groupId != b.groupId) return;
      // 「声を送る」の声は "v:" から始まる。アラームの画面が出ている間は、そちらで流す
      final sent = t.talkId.startsWith('v:');
      if (sent && (alarmRinging || _snoozeAt != null)) return;
      // 待ちきれずにアプリが流した声は、もう流さない
      if (!_claimedTalks.add(t.talkId)) return;
      // 個人あての声は "d:" から始まる
      final talk = sent
          ? await b.voiceTalk(t.talkId.substring(2))
          : t.talkId.startsWith('d:')
          ? await b.directTalk(t.talkId.substring(2))
          : await b.talk(t.talkId);
      final a = talk?.audio;
      if (talk != null && !isBlocked(talk.from)) _setReplyTo(talk.to == myId ? talk.from : null);
      // リアルタイムで聞いたばかりの声は、録音でもう一度流さない（Web版と同じ）
      final heard = !sent && talk != null && (live?.heardLiveRecently(talk.from) ?? false);
      if (a != null && (sent ? playVoices : playTalks) && !heard && !isBlocked(talk!.from)) {
        await voice.play(a);
        if (sent) markVoiceHeard(talk.id);
        await Future<void>.delayed(Duration(seconds: talk.seconds));
      }
    } finally {
      await walkie?.finished();
    }
  }

  /// iPhoneの「話す」ボタンで話す相手。最後に届いた声が自分だけあてならその人、全員あてならグループ（null）。
  /// だれに届くかは、iPhoneのトランシーバーの画面にも出す。
  String? _replyTo;

  void _setReplyTo(String? id) {
    if (id == _replyTo) return;
    _replyTo = id;
    walkie?.showReplyTo(id == null ? null : memberName(id));
  }

  /// いまの話が、iPhoneの「話す」ボタンで始まったものか。
  bool _systemTalk = false;

  /// iPhoneの「話す」ボタンが押された・離された（ロック画面や、ほかのアプリを使っているとき）。
  /// 押している間の声を録音し、離したら送る。
  Future<void> onTransmit(bool on) async {
    if (!on) {
      if (_systemTalk) await endTalk();
      return;
    }
    if (talking) {
      await walkie?.stopTransmitting(); // アプリの中のボタンで話している
      return;
    }
    _systemTalk = true;
    final ok = await startTalk(to: _replyTo);
    if (!ok) {
      _systemTalk = false;
      await walkie?.stopTransmitting();
    } else if (!(walkie?.transmitting ?? false)) {
      await endTalk(); // 準備している間に離した
    }
  }

  String talkerName(Talk t) =>
      t.from == myId ? 'あなた' : '${members.where((m) => m.id == t.from).firstOrNull?.name ?? 'メンバー'}さん';

  /// 話し始める。[to] を渡すとその人にだけ、なければグループ全員に届く。
  /// マイクが使えなければ false。30秒たつと自動で送る。
  Future<bool> startTalk({String? to}) async {
    if (talking) return true;
    final ok = await voice.start(system: _systemTalk);
    talking = ok;
    talkingTo = ok ? to : null;
    _recording = ok;
    _pendingWav = null;
    _lastPartner = null;
    _partnerLeftAt = null;
    _noteConversation();
    // アプリを開いている相手には、話している声をその場で流し続ける（押し直すまで）
    // （iPhoneの「話す」ボタンのときは、画面が出ていないので録音だけで届ける）
    if (ok && !_systemTalk) live?.start(_targets(to));
    _talkLimit?.cancel();
    if (ok) _talkLimit = Timer(const Duration(seconds: maxTalkSeconds), _onTalkLimit);
    notifyListeners();
    return ok;
  }

  List<String> _targets(String? to) => to == null ? [
    for (final m in others)
      if (!isBlocked(m.id)) m.id,
  ] : [to];

  bool _recording = false;
  Uint8List? _pendingWav;

  /// 直前の話が、全員にリアルタイムで届いたか（録音は送っていない）。
  bool lastTalkLive = false;

  /// 録音で届けられるのは30秒まで。リアルタイムでつながっていれば、そのまま話し続けられる。
  Future<void> _onTalkLimit() async {
    if (!talking) return;
    if (liveListeners > 0) {
      // つながっていない人のために、最初の30秒の録音だけ取っておく
      _recording = false;
      _pendingWav = await voice.stop();
      return;
    }
    final sent = await endTalk();
    _autoSent.add(sent);
  }

  /// 話し終えた。録音（1秒以上）を送る（リアルタイムで聞こえていた人の端末では流れない）。届けられたら true。
  /// 会話から電話に切り替えるときは [send] を false にして、録音を送らない。
  Future<bool> endTalk({bool send = true}) async {
    if (!talking) return false;
    _talkLimit?.cancel();
    final to = talkingTo;
    talking = false;
    talkingTo = null;
    if (_systemTalk) {
      _systemTalk = false;
      if (walkie?.transmitting ?? false) walkie?.stopTransmitting(); // 録音の上限になった
    }
    notifyListeners();
    final heard = await live?.stop() ?? const <String>{};
    final wav = _recording ? await voice.stop() : _pendingWav;
    _recording = false;
    _pendingWav = null;
    if (!send) return heard.isNotEmpty;
    final targets = _targets(to);
    lastTalkLive = targets.isNotEmpty && targets.every(heard.contains);
    // 録音はいつも送る。「つながった」だけでは相手に聞こえていたとは限らない（音を鳴らせない状態など）。
    // リアルタイムで実際に聞こえていた人の端末は、届いた録音を流さない（二重に聞こえない）。
    if (wav == null) return heard.isNotEmpty;
    final sec = wavSeconds(wav).clamp(0, maxTalkSeconds);
    if (sec < 1) return heard.isNotEmpty;
    if (to == null) {
      _send((b) => b.sendTalk(wav, sec));
    } else {
      _send((b) => b.sendDirectTalk(to, wav, sec));
    }
    return true;
  }

  // ---- グループ共通の起きる時刻 ----

  /// グループ共通の起きる時刻。未設定なら null。
  GroupWake? groupWake;
  int? _myGroupWakeSeen;
  int _appliedLocally = 0;

  /// だれかが「みんなの起きる時刻」を決めたら、自分のアラームもその時刻に合わせる。
  /// 合わせたあとに自分で変えるのは自由。
  void _maybeApplyGroupWake() {
    final w = groupWake;
    final seen = _myGroupWakeSeen;
    if (w == null || seen == null || !hasMe) return;
    if (w.version <= seen || w.version <= _appliedLocally) return;
    _appliedLocally = w.version;
    _setMyMinuteLocally(w.minute);
    _send((b) => b.applyGroupWake(w.minute, w.version));
  }

  /// 「みんなの起きる時刻」を決める。自分のアラームもその時刻になる。
  void setGroupWakeTime(int minute) {
    groupWake = GroupWake(minute: minute, byName: _remoteMyName ?? 'あなた', version: groupWake?.version ?? 0);
    _setMyMinuteLocally(minute);
    _send((b) => b.setPlannedMinute(minute));
    _send((b) => b.setGroupWake(minute, _remoteMyName ?? 'メンバー'));
    _addMessage(ChatKind.system, '$_meLabelが、みんなの起きる時刻を${formatMinute(minute)}にしました');
    notifyListeners();
  }

  void _onClips(List<VoiceClip> remote) {
    _remoteClips = remote;
    _remoteClipsLoaded = true;
    _mergeClips();
    _autoPlayVoices();
  }

  bool _remoteClipsLoaded = false;

  List<VoiceClip> _remoteClips = const [];

  /// サーバーの録音に、録った人の名前を付けて一覧に入れる。
  void _mergeClips() {
    String nameOf(String? id) => id == myId ? 'あなた' : (members.where((m) => m.id == id).firstOrNull?.name ?? 'メンバー');
    clips
      ..removeWhere((c) => c.remote)
      ..addAll([
        for (final c in _remoteClips)
          VoiceClip(
            id: c.id,
            title: c.title,
            seconds: c.seconds,
            by: nameOf(c.ownerId),
            audio: c.audio,
            ownerId: c.ownerId,
            remote: true,
          ),
      ]);
    notifyListeners();
  }

  void _onMessages(List<ChatMessage> remote) {
    // 開いている間に届いた、ほかの人のチャットを数えてお知らせする（最初の読み込みは数えない）
    if (_chatLoaded) {
      var added = remote.length - _allChat.length;
      if (added <= 0 && remote.isNotEmpty && _allChat.isNotEmpty && !identical(remote.last, _allChat.last)) {
        final a = remote.last, b = _allChat.last;
        if (a.text != b.text || a.from != b.from || a.minute != b.minute) added = 1;
      }
      for (final m in remote.skip(remote.length - added.clamp(0, remote.length))) {
        if (m.kind == ChatKind.system || m.from == null || m.from == myId || isBlocked(m.from)) continue;
        unreadChat++;
        _incoming.add(m);
      }
    }
    _chatLoaded = true;
    _allChat
      ..clear()
      ..addAll(remote);
    notifyListeners();
  }

  bool _chatLoaded = false;

  /// まだ見ていない、ほかの人からのチャットの数。
  int unreadChat = 0;
  final _incoming = StreamController<ChatMessage>.broadcast();

  /// 開いている間に届いた、ほかの人からのチャット。
  Stream<ChatMessage> get incomingChat => _incoming.stream;

  void markChatRead() {
    if (unreadChat == 0) return;
    unreadChat = 0;
    notifyListeners();
  }

  String memberName(String? id) => id == myId ? 'あなた' : (members.where((m) => m.id == id).firstOrNull?.name ?? 'メンバー');

  void _send(Future<Object?> Function(GroupBackend b) call) {
    final b = backend;
    if (b == null) return;
    call(b).catchError((Object e) {
      lastError = e;
      notifyListeners();
      return null;
    });
  }

  /// サーバーとつながっていなくても使う端末内のデータ。
  void _seedLocal() {
    clips.addAll([
      VoiceClip(id: 'c1', title: 'おはよう！起きて〜', seconds: 6, by: 'あなた'),
      VoiceClip(id: 'c2', title: '遅刻するぞー！', seconds: 8, by: 'あなた'),
      VoiceClip(id: 'c3', title: '朝ごはんできてるよ', seconds: 5, by: 'あなた'),
    ]);
    _clipSeq = clips.length;
    groupClipId = 'c1';
  }

  void _seed() {
    members.addAll([
      Member(id: myId, name: 'あなた', plannedMinute: 430, status: WakeStatus.sleeping),
      Member(id: 'yuto', name: 'ゆうと', plannedMinute: 390, status: WakeStatus.awake, wokeMinute: 388),
      Member(id: 'saki', name: 'さき', plannedMinute: 420, status: WakeStatus.sleeping),
      Member(id: 'ken', name: 'けん', plannedMinute: 420, status: WakeStatus.sleeping),
      Member(id: 'mio', name: 'みお', plannedMinute: 465),
    ]);
    _seedLocal();
    final t = DateTime(2026, 12, 20, 6);
    _worldPosts = [
      WorldPost(
        id: 'w1',
        uid: 'x1',
        name: 'Ana',
        hour: 6,
        at: t.add(const Duration(minutes: 6)),
        text: 'おはよう！今日もいい一日にしよう',
      ),
      WorldPost(
        id: 'w2',
        uid: 'x2',
        name: 'Jonas',
        hour: 6,
        at: t.add(const Duration(minutes: 22)),
        text: '起きた！コーヒー飲む',
      ),
      WorldPost(id: 'w3', uid: 'x3', name: 'Mei', hour: 6, at: t.add(const Duration(minutes: 41)), text: '一緒にがんばろう'),
    ];
    _allChat.addAll([
      ChatMessage(kind: ChatKind.text, from: 'saki', text: '明日7時ね、起こしてー', minute: 23 * 60 + 40),
      ChatMessage(kind: ChatKind.text, from: myId, text: 'まかせて', minute: 23 * 60 + 41),
      ChatMessage(kind: ChatKind.system, text: 'ゆうとさんが6:28に起きました（一番乗り）'),
      ChatMessage(kind: ChatKind.voice, from: 'yuto', text: '0:08', minute: 390),
      ChatMessage(kind: ChatKind.text, from: 'yuto', text: 'みんなおはよう！さきとけんまだ寝てる？', minute: 391),
    ]);
  }

  // ---- 声を送る ----

  /// 新しく録音した声を送る。ライブラリにも保存する。
  VoiceClip sendNewRecording(String memberId, {Uint8List? audio, int seconds = 8}) {
    final target = member(memberId);
    final clip = _addClip('${target.name}$sentSuffix', seconds, audio);
    target.voicesReceived++;
    if (audio != null) {
      _send((b) async => b.sendVoice(target.id, await b.addClip(clip.title, seconds, audio)));
    } else {
      _send((b) => b.addVoiceTo(target.id));
    }
    notifyListeners();
    return clip;
  }

  /// 声を送るために作った録音のタイトルの終わり。これで終わる録音はライブラリに出さず、24時間で消える。
  static const sentSuffix = 'さんへの録音';

  /// ライブラリに出す録音：自分で保存したものと、グループの目覚まし音。
  List<VoiceClip> get libraryClips => clips.where((c) => !c.title.endsWith(sentSuffix) || c.id == groupClipId).toList();

  /// 送らずにライブラリへ保存する。タイトルが空なら「新しい録音 N」。
  VoiceClip saveRecording({String title = '', Uint8List? audio, int seconds = 8}) {
    final t = title.trim();
    final clip = _addClip(t.isEmpty ? '新しい録音 ${_clipSeq + 1}' : t, seconds, audio);
    if (audio != null) _send((b) => b.addClip(clip.title, seconds, audio));
    notifyListeners();
    return clip;
  }

  /// 手元のライブラリに足す。同期中は、サーバーから戻ってきた時点で差し替わる。
  VoiceClip _addClip(String title, int seconds, Uint8List? audio) {
    final clip = VoiceClip(
      id: 'c${++_clipSeq}',
      title: title,
      seconds: seconds,
      by: me.name,
      audio: audio,
      ownerId: myId,
    );
    // 同期中に録音を保存したときは、サーバーからの一覧に任せる（二重に並ばないように）。
    if (backend == null || audio == null) clips.add(clip);
    return clip;
  }

  /// ライブラリの声を送る。
  void sendClip(String memberId, String clipId) {
    final target = member(memberId);
    final c = clip(clipId);
    target.voicesReceived++;
    if (c.remote) {
      _send((b) => b.sendVoice(target.id, c.id));
    } else {
      _send((b) => b.addVoiceTo(target.id));
    }
    notifyListeners();
  }

  void setGroupClip(String clipId) {
    final c = clip(clipId);
    groupClipId = c.id;
    if (c.remote || BuiltinSound.isBuiltin(c.id)) _send((b) => b.setGroupClip(c.id));
    notifyListeners();
  }

  /// 再生する。録音データのない見本なら false。
  bool playClip(VoiceClip c) {
    final audio = c.audio;
    if (audio == null) return false;
    voice.play(audio);
    return true;
  }

  /// アラームの音を1回鳴らす。声がなければ電子音。鳴らした長さ（秒）を返す。
  int ringOnce() {
    final c = alarmVoice.clip;
    if (playClip(c)) return c.seconds;
    final beep = builtinClip(defaultSoundId)!;
    voice.play(beep.audio!);
    return beep.seconds;
  }

  /// アラームの音を、止めるまでくり返し鳴らす（「起きた！」か「あと5分」を押すまで）。
  /// 音のあとに少し間を入れたものを、途切れずにくり返す。
  void ringLoop() {
    final c = alarmVoice.clip;
    final audio = c.audio ?? builtinClip(defaultSoundId)!.audio!;
    voice.play(withTrailingSilence(audio, const Duration(milliseconds: 800)), loop: true);
  }

  /// 今日自分あてに届いた声（新しい順）。録音がまだ読み込めていないものは除く。
  /// 届いた声や録音を残しておく時間。
  static const keepVoicesFor = Duration(hours: 24);
  Timer? _cleanupTimer;

  void _cleanup() {
    backend?.cleanupOld(keepVoicesFor).catchError((Object _) {});
  }

  List<({VoiceClip clip, Member? from, DateTime at, String id})> get voicesForMe => [
    for (final v in _voicesToMe)
      if (now.difference(v.at) < keepVoicesFor && !isBlocked(v.from))
        if (clips.where((c) => c.id == v.clipId).firstOrNull case final c?)
          (clip: c, from: members.where((m) => m.id == v.from).firstOrNull, at: v.at, id: v.id),
  ];

  /// 届いた声を聞いた、と送った人に知らせる（1つの声につき1回だけ）。
  void markVoiceHeard(String voiceId) {
    if (backend == null || voiceId.isEmpty || !_markedHeard.add(voiceId)) return;
    final v = _voicesToMe.where((x) => x.id == voiceId).firstOrNull;
    if (v != null && v.heardAt != null) return;
    _send((b) => b.markVoiceHeard(voiceId));
  }

  final Set<String> _markedHeard = {};

  /// 今朝この人に送った、いちばん新しい声を聞いてもらえたか。送っていなければ null。
  bool? sentVoiceHeard(String memberId) {
    final v = _voicesFromMe.where((x) => x.to == memberId && now.difference(x.at) < keepVoicesFor).firstOrNull;
    return v == null ? null : v.heardAt != null;
  }

  /// アラームで鳴らす音：設定した目覚まし音に固定（届いた声で置き換えない）。
  ({VoiceClip clip, Member? from}) get alarmVoice => (clip: groupClip, from: null);

  /// アラームが鳴っている最中（または「あと5分」の間）に届いた声。アラーム画面で1回流してから、目覚まし音に戻る。
  ({VoiceClip clip, Member? from, String voiceId})? _ringVoice;
  bool get hasRingVoice => _ringVoice != null;

  /// 届いた声を受け取る（受け取ったら空になる）。
  ({VoiceClip clip, Member? from, String voiceId})? takeRingVoice() {
    final v = _ringVoice;
    _ringVoice = null;
    return v;
  }

  // ---- 起床 ----

  void wakeUp() {
    nativeAlarm?.stopRinging();
    _stoppedOn = now;
    _snoozeAt = null;
    if (me.status == WakeStatus.awake) return;
    me
      ..status = WakeStatus.awake
      ..wokeMinute = nowMinute;
    final text = '$_meLabelが${formatMinute(nowMinute)}に起きました';
    if (backend == null) {
      _allChat.add(ChatMessage(kind: ChatKind.system, text: text));
    } else {
      final at = now;
      final planned = me.plannedMinute;
      _send((b) => b.markAwake(at));
      _send((b) => b.logWake(at, planned));
      _send((b) => b.addMessage(ChatKind.system, text));
    }
    notifyListeners();
  }

  // ---- アラーム ----

  /// このグループのアラームがオンか。オンにできるのは、入っているグループのうち1つだけ。
  /// （デモでは、この端末だけのオン・オフ）
  bool get alarmOn {
    final b = backend;
    if (b == null) return _demoAlarmOn;
    return !_settingsLoaded || alarmGroupId == b.groupId; // 設定を受け取るまでは、鳴らすほうに倒す
  }

  bool _demoAlarmOn = true;

  /// 「あと5分」で次に鳴らす時刻。
  DateTime? _snoozeAt;

  /// 「あと5分」で次に鳴らす時刻（0:00からの分）。表示用。
  int? get snoozeUntil {
    final t = _snoozeAt;
    return t == null ? null : t.hour * 60 + t.minute;
  }

  /// おやすみモードにした時刻。アラームは、おやすみモード中だけ鳴る。
  DateTime? _armedAt;

  /// アラームを止めた（起きた）時刻。
  DateTime? _stoppedOn;

  /// おやすみモードにしてから、アラームを止めたか。
  bool get alarmStopped {
    final s = _stoppedOn, a = _armedAt;
    return s != null && (a == null || s.isAfter(a));
  }

  /// おやすみモードにする。この時刻のあとに来る「起きる時刻」に鳴る。
  /// その日にすでに「起きた！」を押していても、もう一度鳴らせる。
  void armAlarm() {
    _armedAt = now;
    _snoozeAt = null;
    notifyListeners();
  }

  void disarmAlarm() {
    _armedAt = null;
    _snoozeAt = null;
  }

  /// 次に鳴らす時刻。おやすみモードでなければ null。
  DateTime? get alarmTarget {
    final a = _armedAt;
    if (a == null || !hasMe) return null;
    final snooze = _snoozeAt;
    if (snooze != null) return snooze;
    final m = alarmMinute;
    var t = DateTime(a.year, a.month, a.day, m ~/ 60, m % 60);
    // おやすみモードにした分より前なら、次の日のその時刻
    if (t.isBefore(DateTime(a.year, a.month, a.day, a.hour, a.minute))) t = t.add(const Duration(days: 1));
    return t;
  }

  void setAlarmTime(int minute) {
    _setMyMinuteLocally(minute);
    _send((b) => b.setPlannedMinute(minute));
    notifyListeners();
  }

  void _setMyMinuteLocally(int minute) {
    final m = me;
    m.plannedMinute = minute;
    if (m.status != WakeStatus.awake) {
      m.status = notAwakeStatus(nowMinute, minute);
    }
    _snoozeAt = null;
  }

  /// このグループのアラームをオン・オフする。オンにすると、ほかのグループのアラームはオフになる。
  void setAlarmOn(bool on) {
    final b = backend;
    if (b == null) {
      _demoAlarmOn = on;
    } else {
      alarmGroupId = on ? b.groupId : null;
      _send((x) => x.setAlarmGroup(on ? b.groupId : null));
    }
    if (!on) _snoozeAt = null;
    notifyListeners();
  }

  /// いま鳴らすべきか。おやすみモード中に、鳴らす時刻から2時間のあいだだけ鳴る。
  bool get alarmDue {
    final t = alarmTarget;
    if (!alarmOn || t == null || alarmStopped) return false;
    final n = now;
    return !n.isBefore(t) && n.isBefore(t.add(const Duration(hours: 2)));
  }

  void snooze() {
    nativeAlarm?.stopRinging();
    _snoozeAt = now.add(const Duration(minutes: 5));
    _addMessage(ChatKind.system, '$_meLabelが「あと5分」を押しました');
  }

  // ---- 記録 ----

  /// 指定日の起床順。今日は実際の状態、過去は仮の履歴。未来は空。
  List<WakeRecord> wakeOrder(DateTime day) {
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(day.year, day.month, day.day);
    if (d.isAfter(today)) return const [];
    final List<WakeRecord> rows;
    if (d == today) {
      rows = [
        for (final m in members)
          WakeRecord(
            name: m.name,
            icon: m.icon,
            minute: m.wokeMinute,
            late: m.wokeMinute != null && m.wokeMinute! > m.plannedMinute + 10,
          ),
      ];
    } else if (backend != null) {
      final key = dayKey(d);
      rows = [
        for (final l in _wakeLogs.where((l) => l.day == key))
          WakeRecord(
            name: l.uid == myId ? me.name : (members.where((m) => m.id == l.uid).firstOrNull?.name ?? '元メンバー'),
            icon: _icons[l.uid],
            minute: l.minute,
            late: l.minute > l.planned + 10,
          ),
      ];
    } else {
      rows = [
        for (var i = 0; i < members.length; i++)
          () {
            final off = ((d.day * 37 + d.month * 11 + i * 53) % 50) - 25;
            return WakeRecord(name: members[i].name, minute: members[i].plannedMinute + off, late: off > 10);
          }(),
      ];
    }
    rows.sort((a, b) {
      if (a.minute == null) return b.minute == null ? 0 : 1;
      if (b.minute == null) return -1;
      return a.minute!.compareTo(b.minute!);
    });
    return rows;
  }

  /// 自分がその日に寝坊したか。記録がなければ null。
  bool? meLateOn(DateTime day) {
    final rec = wakeOrder(day).where((r) => r.name == me.name && r.minute != null);
    return rec.isEmpty ? null : rec.first.late;
  }

  /// 直近7日間（今日を含む）の一番乗り回数。
  Map<String, int> firstPlaceCounts() {
    final counts = {for (final m in members) m.name: 0};
    for (var i = 0; i < 7; i++) {
      final order = wakeOrder(now.subtract(Duration(days: i)));
      if (order.isNotEmpty && order.first.minute != null) {
        counts[order.first.name] = (counts[order.first.name] ?? 0) + 1;
      }
    }
    return counts;
  }

  // ---- チャット ----

  void sendChatText(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    _addMessage(ChatKind.text, t);
  }

  /// 「ご意見・こまったこと」を作った人に送る。送れなければ、画面に出す一言を返す。
  Future<String?> sendFeedback(String text) async {
    final b = backend;
    if (b == null) return null; // デモでは送らない
    try {
      await b.sendFeedback(text);
      return null;
    } catch (_) {
      return '送れませんでした。通信を確かめて、もう一度お試しください';
    }
  }

  /// 録音した声をチャットに送る。送れなければ、画面に出す一言を返す。
  Future<String?> sendChatVoice({required Uint8List audio, required int seconds}) async {
    final text = '0:${seconds.toString().padLeft(2, '0')}';
    final b = backend;
    if (b == null) {
      _addMessage(ChatKind.voice, text, audio: audio);
      return null;
    }
    try {
      await b.addMessage(ChatKind.voice, text, audio: audio);
      return null;
    } catch (_) {
      return '声を送れませんでした。通信を確かめて、もう一度お試しください';
    }
  }

  /// デモでは手元に足し、同期中はサーバーに送る（届いたものが一覧に反映される）。
  void _addMessage(ChatKind kind, String text, {Uint8List? audio}) {
    if (backend == null) {
      _allChat.add(
        ChatMessage(kind: kind, from: kind == ChatKind.system ? null : myId, text: text, minute: nowMinute, audio: audio),
      );
    } else {
      _send((b) => b.addMessage(kind, text, audio: audio));
    }
    notifyListeners();
  }

  /// チャットのお知らせに使う自分の呼び名。
  String get _meLabel => backend == null ? 'あなた' : '${_remoteMyName ?? 'メンバー'}さん';
  String? _remoteMyName;

  // ---- せかいの朝クラブ（アプリを使う全員のオープンチャット） ----

  static const worldHours = [4, 5, 6, 7, 8];

  /// いまの部屋の投稿（ブロックした人・通報したものは出さない）。
  List<WorldPost> get worldPosts => _worldPosts
      .where((p) => p.hour == worldHour && !_hiddenWorld.contains(p.id) && !isBlocked(p.uid))
      .toList();

  bool isMyWorldPost(WorldPost p) => p.uid == myId;

  /// せかいの朝クラブのルールに同意したか（最初の投稿の前に確認する）。
  bool worldRulesAgreed = false;

  void agreeWorldRules() {
    worldRulesAgreed = true;
    notifyListeners();
    backend?.agreeWorldRules().catchError((Object _) {});
  }

  void _watchWorld() {
    final b = backend;
    if (b == null) return;
    _worldSub?.cancel();
    _worldPosts = [];
    _worldSub = b
        .worldPosts(worldHour)
        .listen(
          (posts) {
            _worldPosts = posts;
            worldError = null;
            notifyListeners();
          },
          onError: (Object e) {
            worldError = 'せかいの朝クラブを読み込めませんでした。通信を確かめてください';
            notifyListeners();
          },
        );
  }

  /// 最初に開いたときは、自分の起きる時刻の部屋を選んでおく。
  void chooseDefaultWorldHour() {
    if (_worldHourChosen || !hasMe) return;
    _worldHourChosen = true;
    final h = (me.plannedMinute ~/ 60).clamp(worldHours.first, worldHours.last);
    if (h != worldHour) setWorldHour(h);
  }

  void setWorldHour(int hour) {
    _worldHourChosen = true;
    worldHour = hour;
    _watchWorld();
    notifyListeners();
  }

  String get _worldName => backend == null ? 'あなた' : (_remoteMyName ?? 'メンバー');

  /// 投稿する。失敗したらエラー文を返す。
  Future<String?> postWorld({String text = '', Uint8List? audio, int seconds = 0}) async {
    final t = text.trim();
    if (t.isEmpty && audio == null) return null;
    if (t.length > 300) return '300文字までにしてください';
    final b = backend;
    if (b == null) {
      _worldPosts = [
        ..._worldPosts,
        WorldPost(
          id: 'local${_worldPosts.length}',
          uid: myId,
          name: _worldName,
          hour: worldHour,
          at: now,
          text: t,
          audio: audio,
          seconds: seconds,
        ),
      ];
      notifyListeners();
      return null;
    }
    try {
      await b.postWorld(worldHour, _worldName, text: t, audio: audio, seconds: seconds);
      return null;
    } catch (_) {
      return '送れませんでした。通信を確かめて、もう一度お試しください';
    }
  }

  Future<void> deleteWorldPost(WorldPost p) async {
    _hiddenWorld.add(p.id);
    notifyListeners();
    await backend?.deleteWorldPost(p.hour, p.id).catchError((Object _) {});
  }

  /// 通報。自分にはすぐ見えなくなり、運営に知らせる。
  Future<void> reportWorld(WorldPost p) async {
    _hiddenWorld.add(p.id);
    notifyListeners();
    await backend?.reportWorldPost(p.hour, p.id, p.uid).catchError((Object _) {});
  }

  static const _offline = '保存できませんでした。通信を確かめて、もう一度お試しください';

  /// ブロック。その人のチャット・投稿は見えなくなり、声・トランシーバー・電話も届かなくなる。
  /// 保存できなければ元に戻して、画面に出す一言を返す。
  Future<String?> block(String id, String name) => _setBlocked(
    {..._blocked, id: name},
    (b) => b.blockUser(id, name),
    then: () => _live?.dropFrom(id),
  );

  Future<String?> unblock(String id) => _setBlocked({..._blocked}..remove(id), (b) => b.unblockUser(id));

  Future<String?> _setBlocked(
    Map<String, String> next,
    Future<void> Function(GroupBackend b) save, {
    VoidCallback? then,
  }) async {
    final before = _blocked;
    _blocked = next;
    then?.call();
    notifyListeners();
    try {
      final b = backend;
      if (b != null) await save(b).timeout(const Duration(seconds: 15));
      return null;
    } catch (_) {
      _blocked = before;
      notifyListeners();
      return _offline;
    }
  }

  /// グループの人か、その人のメッセージ（[messageId]）を運営に通報する。通報したメッセージは自分には出なくなる。
  Future<String?> report(String targetId, ReportReason reason, {String? messageId}) async {
    try {
      await backend?.reportMember(targetId, reason, messageId: messageId).timeout(const Duration(seconds: 15));
    } catch (_) {
      return '通報を送れませんでした。通信を確かめて、もう一度お試しください';
    }
    if (messageId != null) {
      _hiddenChat.add(messageId);
      notifyListeners();
    }
    return null;
  }
}

/// 画面ツリーにAppStateを渡す。
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// グループの一覧に戻る（入っているグループを選び直す・作る・招待コードで入る）。
class GroupActions {
  const GroupActions({required this.showList, this.onClosed});

  final VoidCallback showList;

  /// グループを抜けた・グループがなくなった。一覧に戻り、[notice] をお知らせする。
  final void Function(String notice)? onClosed;
}
