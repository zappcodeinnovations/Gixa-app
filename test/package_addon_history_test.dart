import 'dart:convert';

import 'package:Gixa/Modules/subscription/model/subscription_history_model.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> oldResponse() => {
  'id': 1,
  'plan': {
    'id': 5,
    'plan_name': 'CLASSIC PLAN',
    'plan_code': 'CLASSIC',
    'plan_type': 'YEARLY',
    'amount': '1699.00',
    'duration_days': 360,
    'description': '',
    'is_recommended': false,
    'is_addon': false,
    'features': [],
  },
  'payment_status': 'SUCCESS',
  'razorpay_order_id': 'order_plan',
  'razorpay_payment_id': null,
  'base_amount': '1699.00',
  'final_amount': '1701.00',
  'total_discount_amount': '0.00',
  'start_date': '2026-12-28T10:00:00+05:30',
  'end_date': '2027-12-23T10:00:00+05:30',
  'status': 'ACTIVE',
  'is_active': true,
  'created_at': '2026-12-28T10:00:00+05:30',
};

Map<String, dynamic> newResponse() => {
  ...oldResponse(),
  'courses_with_plan': [
    {'id': 44, 'name': 'MBBS', 'amount': '2.00'},
    {'id': 224, 'name': 'DNB', 'amount': '0.00'},
  ],
  'specialties_with_plan': [
    {'id': 12, 'name': 'Anaesthesia', 'course_name': 'M.D.', 'amount': '0.00'},
  ],
  'addons': [
    {
      'type': 'SPECIALTY',
      'course_name': 'DNB',
      'items': [
        {'id': 699, 'name': 'Emergency Medicine', 'amount': '500.00'},
      ],
      'total_amount': '500.00',
      'payment_status': 'SUCCESS',
      'razorpay_order_id': 'order_addon',
      'razorpay_payment_id': 'pay_addon',
      'purchased_on': '2026-12-28T11:20:00+05:30',
    },
  ],
  'addons_total': '500.00',
  'grand_total': '2201.00',
};

void checkNewFields(SubscriptionHistory item) {
  expect(item.coursesWithPlan.map((e) => e.name), ['MBBS', 'DNB']);
  expect(item.coursesWithPlan.map((e) => e.isFree), [false, true]);
  expect(item.specialtiesWithPlan.single.courseName, 'M.D.');

  final addon = item.addons.single;
  expect(addon.isSpecialty, isTrue);
  expect(addon.courseName, 'DNB');
  expect(addon.items.single.name, 'Emergency Medicine');
  expect(addon.razorpayOrderId, 'order_addon');
  expect(addon.razorpayPaymentId, 'pay_addon');
  expect(
    addon.purchasedOn!.isAtSameMomentAs(DateTime.utc(2026, 12, 28, 5, 50)),
    isTrue,
  );
  expect(item.addonsTotal, '500.00');
  expect(item.grandTotal, '2201.00');
}

void main() {
  test('reads plan items and paid add-ons', () {
    checkNewFields(SubscriptionHistory.fromJson(newResponse()));
  });

  test('keeps add-ons when saved for offline use', () {
    final saved = jsonEncode(
      SubscriptionHistory.fromJson(newResponse()).toJson(),
    );
    checkNewFields(SubscriptionHistory.fromJson(jsonDecode(saved)));
  });

  test('works with the old API response', () {
    final item = SubscriptionHistory.fromJson(oldResponse());
    expect(item.coursesWithPlan, isEmpty);
    expect(item.specialtiesWithPlan, isEmpty);
    expect(item.addons, isEmpty);
    expect(item.grandTotal, '1701.00');
  });
}
