import 'package:flutter/material.dart';
import 'package:handy_core/handy_core.dart';

import 'booking.dart';
import 'payments.dart';
import 'request.dart';
import 'support.dart';

/// The screen for one of the website's addresses, as notifications and answers name them.
Widget? customerPage(String link) {
  final chat = RegExp(r'#messages-([A-Za-z0-9_-]+)$').firstMatch(link)?[1];
  if (chat != null) return ChatScreen(id: chat);
  final parts = Uri.tryParse(link)?.pathSegments ?? const [];
  return switch (parts) {
    ['customer', 'bookings', final id] => BookingScreen(id: id),
    ['customer', 'requests', final id] => RequestScreen(id: id),
    ['customer', 'payments', final id] => PaymentScreen(orderId: id),
    ['customer', 'payments'] => const PaymentsScreen(),
    ['customer', 'support', final id] => CaseScreen(id: id),
    ['customer', 'support'] => const CasesScreen(),
    ['technician', ...] => const _OtherApp(),
    _ => null,
  };
}

/// News about an application to become a technician, which is followed in the other app.
class _OtherApp extends StatelessWidget {
  const _OtherApp();
  @override
  Widget build(BuildContext context) => SubPage(
        title: context.t('Work as a technician'),
        body: Center(child: SingleChildScrollView(child: EmptyState(icon: LucideIcons.hardHat, title: context.t('Continue in the technician app'), body: context.t('Your application and your jobs as a technician are in the Handy Ceylon Technician app. Log in there with the same account.')))),
      );
}
