import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handy_ceylon_customer/main.dart';
import 'package:handy_ceylon_customer/src/account.dart';
import 'package:handy_ceylon_customer/src/addresses.dart';
import 'package:handy_ceylon_customer/src/links.dart';
import 'package:handy_ceylon_customer/src/new_request.dart';
import 'package:handy_ceylon_customer/src/services.dart';
import 'package:handy_ceylon_customer/src/tabs.dart';
import 'package:handy_ceylon_customer/src/technicians.dart';
import 'package:handy_core/handy_core.dart';
import 'package:handy_core/testing.dart';

/// Real answers of the website, recorded from its test data.
final _answers = (jsonDecode(File('test/answers.json').readAsStringSync()) as Map).cast<String, dynamic>();

StandInSite _siteOf(String who) => StandInSite((jsonDecode(jsonEncode(_answers[who])) as Map).cast<String, dynamic>());

Future<HandyApp> _open(WidgetTester tester, StandInSite site, {Lang lang = Lang.en, String? look, Size size = const Size(390, 844), double text = 1, StandInBackend? backend}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..padding = FakeViewPadding(top: 47, bottom: 34);
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final app = (await tester.runAsync(() => standInApp(kind: AppKind.customer, site: site, lang: lang, look: look, backend: backend, pageFor: customerPage)))!;
  await tester.runAsync(app.start);
  await tester.pumpWidget(HandyRoot(app: app, welcome: welcome, home: (_) => const CustomerTabs()));
  await _settle(tester);
  return app;
}

/// Answers arrive and pages slide in; waiting for everything to stand still would wait for ever, because some of it always moves.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _see(WidgetTester tester, Finder what) async {
  for (var i = 0; i < 10 && what.evaluate().isEmpty; i++) {
    await _settle(tester);
  }
  expect(what, findsWidgets);
}

BuildContext _here(WidgetTester tester) => tester.element(find.byType(Scaffold).last);

Future<void> _tap(WidgetTester tester, String text) async {
  final there = find.text(text).last;
  await tester.ensureVisible(there);
  await tester.pump();
  await tester.tap(there);
  await _settle(tester);
}

/// Every problem Flutter noticed, such as something too wide for the screen.
void _fine(WidgetTester tester, String where) {
  final problem = tester.takeException();
  if (problem != null) fail('$where: ${'$problem'.split('\n').take(3).join(' ')}');
}

Future<void> _toEnd(WidgetTester tester) async {
  final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable();
  if (list.evaluate().isEmpty) return;
  for (var i = 0; i < 12; i++) {
    final position = tester.state<ScrollableState>(list.last).position;
    if (position.pixels >= position.maxScrollExtent) break;
    position.jumpTo((position.pixels + 500).clamp(0, position.maxScrollExtent));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The address of the first recorded job for which [fits] holds.
String _job(String who, bool Function(Json answer) fits) {
  final screens = ((_answers[who] as Map)['screens'] as Map).cast<String, dynamic>();
  final key = screens.keys.firstWhere((k) => k.startsWith('customer/booking?') && fits((screens[k] as Map).cast<String, dynamic>()));
  return '/customer/bookings/${key.split('?id=').last}';
}

Json _allowed(Json answer) => answer.child('booking')!.child('allowed')!;

void main() {
  setUpAll(() => loadLetters('packages/handy_core'));

  /// Every recorded page, and the ones that stand on their own.
  Map<String, Widget> pagesOf(String who) {
    final recorded = ((_answers[who] as Map)['screens'] as Map).keys.cast<String>();
    return {
      for (final screen in recorded)
        if (switch (Uri.parse(screen)) {
              Uri(path: 'customer/booking', :final queryParameters) => customerPage('/customer/bookings/${queryParameters['id']}'),
              Uri(path: 'customer/request', :final queryParameters) => customerPage('/customer/requests/${queryParameters['id']}'),
              Uri(path: 'customer/payment', :final queryParameters) => customerPage('/customer/payments/${queryParameters['id']}'),
              Uri(path: 'customer/case', :final queryParameters) => customerPage('/customer/support/${queryParameters['id']}'),
              Uri(path: 'conversation', :final queryParameters) => customerPage('/customer#messages-${queryParameters['id']}'),
              Uri(path: 'customer/technician', :final queryParameters) => TechnicianScreen(id: queryParameters['id']!),
              Uri(path: 'customer/compare', :final queryParametersAll) => CompareScreen(ids: queryParametersAll['id']!),
              Uri(path: 'customer/payments') => customerPage('/customer/payments'),
              Uri(path: 'customer/cases') => customerPage('/customer/support'),
              Uri(path: 'customer/technicians') => const TechniciansScreen(),
              Uri(path: 'customer/addresses') => const AddressesScreen(),
              Uri(path: 'catalogue') => const ServicesScreen(),
              _ => null,
            }
            case final page?)
          screen: page,
      if (who == 'nimal') ...{'new request': const NewRequestScreen(), 'new address': const AddressForm(), 'profile': const ProfileScreen()},
    };
  }

  for (final (name, size, text) in const [('a small phone', Size(320, 568), 1.0), ('a phone with large letters', Size(390, 844), 1.3), ('a tablet', Size(820, 1180), 1.0), ('a phone on its side', Size(844, 390), 1.0)]) {
    for (final lang in Lang.values) {
      testWidgets('every page fits $name in ${lang.name}', (tester) async {
        final look = lang == Lang.si ? 'dark' : 'light';
        for (final who in _answers.keys) {
          await _open(tester, _siteOf(who), lang: lang, look: look, size: size, text: text);
          for (final tab in who == 'nimal' ? [0, 1, 2, 3] : const <int>[]) {
            CustomerTabs.go(_here(tester), tab);
            await _settle(tester);
            _fine(tester, 'tab $tab');
            await _toEnd(tester);
            _fine(tester, 'tab $tab, scrolled');
          }
          for (final MapEntry(key: where, value: page) in pagesOf(who).entries) {
            unawaited(open(_here(tester), page));
            await _settle(tester);
            _fine(tester, where);
            expect(find.byIcon(LucideIcons.searchX), findsNothing, reason: '$where was not found');
            await _toEnd(tester);
            _fine(tester, '$where, scrolled');
            Navigator.of(_here(tester)).pop();
            await _settle(tester);
          }
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  }

  testWidgets('a quotation is approved only after saying so twice', (tester) async {
    final site = _siteOf('nimal'), link = _job('nimal', (a) => _allowed(a).maybe('decideQuotationId') != null);
    await _open(tester, site);
    unawaited(open(_here(tester), customerPage(link)!));
    await _settle(tester);
    await _tap(tester, 'Approve and confirm');
    expect(find.text('Approve this quotation?'), findsOneWidget);
    expect(site.done, isEmpty);
    await _tap(tester, 'Approve and confirm');
    final asked = site.done.singleWhere((d) => d.name == 'decideQuotation').values! as Map;
    expect(asked, containsPair('decision', 'approve'));
    expect(asked['quotationId'], isNotEmpty);
  });

  testWidgets('rejecting a quotation needs a reason', (tester) async {
    final site = _siteOf('nimal'), link = _job('nimal', (a) => _allowed(a).maybe('decideQuotationId') != null);
    site.refuse['decideQuotation'] = 'Tell the technician why.';
    await _open(tester, site);
    unawaited(open(_here(tester), customerPage(link)!));
    await _settle(tester);
    await _tap(tester, 'Reject');
    await _tap(tester, 'Reject and cancel job');
    expect(find.text('Tell the technician why.'), findsWidgets);
    expect(find.text('Reject this quotation'), findsOneWidget); // still there, to try again
  });

  testWidgets('a finished job is confirmed, and a visit too', (tester) async {
    final site = _siteOf('nimal');
    await _open(tester, site);
    unawaited(open(_here(tester), customerPage(_job('nimal', (a) => _allowed(a).maybe('answerCompletionId') != null))!));
    await _settle(tester);
    await _tap(tester, "Confirm it's finished");
    expect(site.done, isEmpty);
    await _tap(tester, 'Yes, the job is finished');
    expect(site.done.map((d) => d.name), contains('confirmCompletion'));
    Navigator.of(_here(tester)).pop();
    await _settle(tester);
    unawaited(open(_here(tester), customerPage(_job('nimal', (a) => _allowed(a).strings('steps').contains('confirm_visit')))!));
    await _settle(tester);
    final confirm = find.textContaining(RegExp('^Confirm visit'));
    await tester.ensureVisible(confirm.last);
    await tester.tap(confirm.last);
    await _settle(tester);
    expect(site.done.singleWhere((d) => d.name == 'bookingStep').values, containsPair('step', 'confirm_visit'));
  });

  testWidgets('paying sends the amount that was shown, and a payment counts only when the website says so', (tester) async {
    final site = _siteOf('nimal'), order = ((_answers['nimal'] as Map)['screens'] as Map).keys.cast<String>().firstWhere((k) => k.startsWith('customer/payment?')).split('?id=').last;
    final link = _job('nimal', (a) => a.child('booking')!.str('status') == 'completed' && a.child('payment')?.child('payable') != null);
    site.gives['startCheckout'] = {'url': '/customer/payments/$order/test', 'fields': <String, dynamic>{}};
    await _open(tester, site);
    unawaited(open(_here(tester), customerPage(link)!));
    await _settle(tester);
    await _tap(tester, 'Pay LKR 8,500 online');
    expect(site.done.singleWhere((d) => d.name == 'startCheckout').values, containsPair('expectedAmountLkr', 8500));
    await _see(tester, find.text('Test payment page'));
    expect(find.text('Payment successful'), findsNothing);
    Navigator.of(_here(tester)).pop();
    await _settle(tester);
    expect(find.text('Payment successful'), findsNothing); // closing the page is not paying

    site.refuse['startCheckout'] = 'The amount has changed. Check it and try again.';
    await _tap(tester, 'Pay LKR 8,500 online');
    expect(find.text('The amount has changed. Check it and try again.'), findsOneWidget);
    expect(find.text('Test payment page'), findsNothing);
  });

  testWidgets('a review is written after the job', (tester) async {
    final site = _siteOf('dilini'), link = _job('dilini', (a) => a.child('review') != null && a.child('review')!.child('review') == null);
    await _open(tester, site);
    unawaited(open(_here(tester), customerPage(link)!));
    await _settle(tester);
    await _tap(tester, 'Write a review');
    await tester.tap(find.descendant(of: find.byType(Stars).last, matching: find.byType(Icon)).at(3));
    await tester.enterText(find.byType(TextField).last, 'Quick and careful.');
    await _tap(tester, 'Post review');
    final asked = site.done.singleWhere((d) => d.name == 'submitReview').values! as Map;
    expect('${asked['rating']}', '4');
    expect(asked, containsPair('comment', 'Quick and careful.'));
  });

  testWidgets('a new request says what is missing at each step', (tester) async {
    final site = _siteOf('nimal');
    await _open(tester, site);
    unawaited(open(_here(tester), const NewRequestScreen(), modal: true));
    await _settle(tester);
    await _tap(tester, 'Continue');
    expect(find.text('Choose a service category'), findsWidgets);
    expect(site.done, isEmpty);
  });

  testWidgets('a driver can be asked for online without a photo, a repair cannot', (tester) async {
    final site = _siteOf('nimal');
    final catalogue = site.screens.child('catalogue')!;
    catalogue['categories'] = [...catalogue.list('categories'), {'id': 'drivers', 'name': 'Drivers', 'description': '', 'icon': 'steering-wheel', 'keywords': <String>[], 'subcategories': <Json>[]}];
    catalogue['services'] = [...catalogue.list('services'), {'id': 'drivers-private', 'categoryId': 'drivers', 'name': 'Private vehicle driver', 'description': '', 'requirements': <String>[]}];
    await _open(tester, site);
    Future<void> ask(String category, String service) async {
      unawaited(open(_here(tester), NewRequestScreen(mode: 'quote_online', categoryId: category, serviceId: service), modal: true));
      await _settle(tester);
      await _tap(tester, 'Continue');
      await tester.enterText(find.byType(TextField).at(0), 'Help for one day');
      await tester.enterText(find.byType(TextField).at(1), 'Kandy and back on Saturday, leaving early.');
      await _tap(tester, 'Continue');
    }

    await ask('drivers', 'drivers-private');
    expect(find.text('When and where'), findsOneWidget);
    Navigator.of(_here(tester)).pop();
    await _settle(tester);
    await ask('electrical', 'electrical-fault-finding');
    expect(find.text('When and where'), findsNothing);
    expect(find.text('Quote Online needs at least one photo or video so technicians can price the job.'), findsWidgets);
  });

  testWidgets('signing in, and what happens without a connection', (tester) async {
    final site = _siteOf('nimal');
    await _open(tester, site, backend: StandInBackend());
    expect(find.text('Get started'), findsOneWidget);
    await _tap(tester, 'Log in');
    await tester.enterText(find.byType(TextField).at(0), 'nimal@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'wrong');
    await _tap(tester, 'Log in');
    expect(find.text('Incorrect email or password.'), findsOneWidget);
    site.offline = true;
    await tester.enterText(find.byType(TextField).at(1), 'right');
    await _tap(tester, 'Log in');
    await _see(tester, find.text("You're offline"));
    site.offline = false;
    await _tap(tester, 'Try again');
    await _see(tester, find.byType(CustomerTabs));
  });
}
