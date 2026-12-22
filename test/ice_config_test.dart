import 'package:flutter_test/flutter_test.dart';
import 'package:group_wakeup/calls/ice_config.dart';

void main() {
  test('config/ice の中身から、使える TURN サーバーだけを取り出す', () {
    expect(IceConfig.parse(null), isEmpty);
    expect(IceConfig.parse({'servers': 'ちがう形'}), isEmpty);
    expect(
      IceConfig.parse({
        'servers': [
          {'urls': 'turn:example.test:3478', 'username': 'u', 'credential': 'p'},
          {'urls': ['turns:example.test:443?transport=tcp']},
          {'username': 'urlsがない'},
        ],
      }),
      [
        {'urls': ['turn:example.test:3478'], 'username': 'u', 'credential': 'p'},
        {'urls': ['turns:example.test:443?transport=tcp']},
      ],
    );
  });
}
