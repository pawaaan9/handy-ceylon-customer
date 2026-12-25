import 'package:flutter/material.dart';
import 'package:handy_core/handy_core.dart';

import 'account.dart';
import 'home.dart';
import 'jobs.dart';

/// The four main pages.
class CustomerTabs extends StatefulWidget {
  const CustomerTabs({super.key, this.start = 0});
  final int start;

  /// Moves to another tab from anywhere inside them.
  static void go(BuildContext context, int tab) => context.findAncestorStateOfType<_CustomerTabsState>()?._go(tab);

  @override
  State<CustomerTabs> createState() => _CustomerTabsState();
}

class _CustomerTabsState extends State<CustomerTabs> {
  late int _tab = widget.start;
  void _go(int tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (left, _) => left ? null : _go(0),
      child: Scaffold(
        body: TabPages(current: _tab, pages: [
          (_) => const HomePage(),
          (_) => const JobsPage(),
          (context) => SheetPage(
                top: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(context.t('Messages'), style: context.text.headlineMedium!.copyWith(color: Colors.white))),
                body: ListView(padding: const EdgeInsets.fromLTRB(20, 26, 20, 32), children: [Centered(child: ChatsPage(empty: context.t('When a technician replies to your request, you can talk to them here.')))]),
              ),
          (_) => const AccountPage(),
        ]),
        bottomNavigationBar: TabsBar(
          current: _tab,
          onTap: _go,
          items: [
            (icon: LucideIcons.house, label: context.t('Home#page'), badge: 0),
            (icon: LucideIcons.clipboardList, label: context.t('Requests'), badge: 0),
            (icon: LucideIcons.messageCircle, label: context.t('Messages'), badge: app.unreadChats),
            (icon: LucideIcons.user, label: context.t('Account'), badge: 0),
          ],
        ),
      ),
    );
  }
}
