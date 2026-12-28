import 'package:Gixa/Modules/subscription/model/subscription_state_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // selected_states rows carry their own row id next to the real state_id
  final states = [
    StateItem.fromJson({'id': 501, 'state_id': 12, 'state_name': 'karnataka'}),
    StateItem.fromJson({'id': 1, 'state_name': 'Maharashtra'}),
    StateItem.fromJson({'state_name': 'Goa'}),
  ];

  test('finds the state id whatever the case and spacing of the name', () {
    expect(StateItem.idForName(states, ' Karnataka '), 12);
    expect(StateItem.idForName(states, 'MAHARASHTRA'), 1);
  });

  test('returns null when the state is unknown, blank or has no id', () {
    expect(StateItem.idForName(states, 'MCC'), isNull);
    expect(StateItem.idForName(states, ''), isNull);
    expect(StateItem.idForName(states, 'Goa'), isNull);
  });
}
