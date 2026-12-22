import 'package:cloud_firestore/cloud_firestore.dart';

/// トランシーバー・電話で相手とつなぐための設定（WebRTC の ICE サーバー）。
///
/// ふだんは無料の STUN だけを使う。会社や学校の Wi-Fi など、直接つながらない回線のために、
/// TURN サーバー（中継）を Firestore の `config/ice` に置けば、アプリを作り直さずに使い始められる。
///
///   config/ice { servers: [ { urls: ['turn:…'], username: '…', credential: '…' } ] }
///
/// TURN のアカウントは持ち主が作る。中身はコードやこのリポジトリには書かない。
class IceConfig {
  IceConfig._();

  static const _stun = {
    'urls': ['stun:stun.l.google.com:19302', 'stun:stun1.l.google.com:19302'],
  };

  static List<Map<String, dynamic>> _extra = const [];
  static Future<void>? _loading;

  /// つなぐときに使う設定。
  static Future<Map<String, dynamic>> get() async {
    await (_loading ??= _load());
    return {
      'iceServers': [_stun, ..._extra],
    };
  }

  static Future<void> _load() async {
    try {
      final d = await FirebaseFirestore.instance
          .collection('config')
          .doc('ice')
          .get()
          .timeout(const Duration(seconds: 3));
      _extra = parse(d.data());
    } catch (_) {
      // 読めなければ STUN だけでつなぐ。次につなぐときに読み直す
      _loading = null;
    }
  }

  /// `config/ice` の中身から、使える TURN サーバーだけを取り出す。
  static List<Map<String, dynamic>> parse(Map<String, dynamic>? data) {
    final list = data?['servers'];
    if (list is! List) return const [];
    return [
      for (final s in list)
        if (s is Map && s['urls'] != null)
          {
            'urls': s['urls'] is List ? [for (final u in s['urls'] as List) '$u'] : ['${s['urls']}'],
            if (s['username'] is String) 'username': s['username'],
            if (s['credential'] is String) 'credential': s['credential'],
          },
    ];
  }
}
