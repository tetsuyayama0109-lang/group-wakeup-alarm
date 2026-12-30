import 'package:flutter_test/flutter_test.dart';
import 'package:group_wakeup/calls/callkit.dart';

void main() {
  test('サーバーから届いた着信は、どのグループのどの電話かがわかる', () {
    expect(callTargetOf({'callId': 'c1', 'groupId': 'g1', 'from': 'u1'}), (groupId: 'g1', callId: 'c1'));
  });

  test('グループがわからない着信は、開いているグループにまかせる', () {
    expect(callTargetOf({'callId': 'c1'}), isNull);
    expect(callTargetOf({'callId': 'c1', 'groupId': ''}), isNull);
    expect(callTargetOf(null), isNull);
  });
}
