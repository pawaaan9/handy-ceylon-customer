import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:handy_core/handy_core.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'booking.dart';

/// What the customer can do about a job's money.
class PayActions extends StatelessWidget {
  const PayActions({super.key, required this.payment});
  final Json payment;

  @override
  Widget build(BuildContext context) {
    final p = payment, t = context.app.t, payable = p.child('payable'), cash = p.child('pendingCash'), online = p.child('online') ?? const {}, checkout = p.child('openCheckout');
    final values = {'bookingId': p.str('bookingId')}, amount = payable?.whole('amountLkr') ?? 0, max = online.whole('maxLkr');
    final parts = <Widget>[
      if (cash != null) _cash(context, cash, values),
      if (checkout != null && checkout.flag('processing'))
        Note(t("Don't pay again. We'll update this page when PayHere confirms it."), title: t('Your payment is being processed'), tone: Tone.warning, action: t('See the payment'), onAction: () => open(context, PaymentScreen(orderId: checkout.str('orderId'))))
      else if (payable != null && cash == null) ...[
        Row2(t('{paymentPurpose} to pay now', {'paymentPurpose': t(purposeLabels[payable.str('purpose')] ?? '')}), formatLkr(amount), strong: true),
        if (!online.flag('available'))
          Note(t("Online payment isn't available right now. You can pay your technician in cash."), tone: Tone.neutral)
        else if (max > 0 && amount > max)
          Note(t('Online payments are limited to {max}. Pay your technician in cash, or contact Handy Ceylon.', {'max': formatLkr(max)}), tone: Tone.neutral)
        else if (p.flag('needsEmail'))
          Note(t('PayHere sends the receipt by email. Add your email address to pay online, or pay your technician in cash.'), tone: Tone.warning, icon: LucideIcons.mail, action: t('Add email'), onAction: () => open(context, const AddEmailScreen()))
        else ...[
          if (checkout != null)
            Note(
              t('You opened the payment page on {startedAt}. If you finished paying, check that payment before paying again.', {'startedAt': formatDateTime(checkout.time('startedAt')!, t.lang)}),
              tone: Tone.warning,
              action: t('Check that payment'),
              onAction: () => open(context, PaymentScreen(orderId: checkout.str('orderId'))),
            ),
          ActButton(t('Pay {amount} online', {'amount': formatLkr(amount)}), icon: LucideIcons.lock, act: () => _pay(context, p.str('bookingId'), amount)),
          Text(t("You'll enter your card details on PayHere's secure page; Handy Ceylon never sees them. You can also pay your technician in cash."), style: context.text.bodySmall),
        ],
      ] else if (p.str('status') == 'awaiting_completion' && payable == null)
        Text(t('Nothing to pay yet. Any visit fee is payable after the inspection, and the rest when the job is complete.'), style: context.text.bodySmall),
      if (p.str('status') == 'refund_due') Note(t("Handy Ceylon will review and refund it. You'll be notified."), title: t('{balance} is owed back to you', {'balance': formatLkr(p.whole('balanceLkr').abs())})),
      if (p.flag('canRequestRefund'))
        HandyButton(
          t('Request a refund'),
          look: Look.outline,
          small: true,
          onPressed: () => ask(
            context,
            title: t('Request a refund'),
            intro: t('Handy Ceylon reviews every request. This covers online payments; settle cash with your technician.'),
            asks: [Ask('reason', t('Why are you asking for a refund?'), kind: AskKind.area, max: 500)],
            action: 'requestRefund',
            values: values,
            submit: t('Send request'),
          ),
        ),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final part in parts) Padding(padding: const EdgeInsets.only(top: 12), child: part)]);
  }

  Widget _cash(BuildContext context, Json cash, Json values) {
    final t = context.app.t, amount = formatLkr(cash.whole('amountLkr')), answer = {...values, 'reportId': cash.str('id')};
    return Panel(
      selected: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('Did you pay {amount} in cash?', {'amount': amount}), style: context.text.titleMedium),
        Text(t('Your technician says you did. Only confirm if you handed over the money.'), style: context.text.bodyMedium),
        gap12,
        HandyButton(t('Yes, I paid'), onPressed: () => ask(context, title: t('Confirm the cash payment'), intro: t("This records the payment. It can't be undone."), action: 'respondCash', values: {...answer, 'decision': 'confirm', 'note': ''}, submit: t('Confirm {amount} in cash', {'amount': amount}))),
        gap8,
        HandyButton(t("That isn't right"), look: Look.danger, onPressed: () => ask(context, title: t("You didn't pay {amount} in cash?", {'amount': amount}), asks: [Ask('note', t('What happened?'), kind: AskKind.area, max: 300)], action: 'respondCash', values: {...answer, 'decision': 'dispute'}, submit: t('Send'))),
      ]),
    );
  }
}

/// Opens PayHere's page. Coming back proves nothing: the payment's own page shows what PayHere confirmed.
Future<void> _pay(BuildContext context, String bookingId, int amount) async {
  final app = context.appNow;
  final answer = await app.api.act('startCheckout', {'bookingId': bookingId, 'expectedAmountLkr': amount});
  if (!context.mounted) return;
  if (!answer.ok) {
    app.changed(); // the amount may be a different one by now
    return say(context, answer.code == 'offline' ? app.t("We couldn't reach Handy Ceylon. You haven't been charged. Try again.") : answer.error ?? '');
  }
  final checkout = answer.json, test = RegExp(r'^/customer/payments/([^/]+)/test$').firstMatch(checkout.str('url'))?[1];
  final orderId = await open<String>(context, test == null ? _PayHereScreen(checkout: checkout) : _TestPayScreen(orderId: test, amount: amount), modal: true);
  app.changed();
  if (orderId != null && context.mounted) await open(context, PaymentScreen(orderId: orderId));
}

/// The order's number, once the page wants to go back to the website.
String? _returned(String url) => RegExp(r'/customer/payments/([A-Za-z0-9_-]+)(?:[?#].*)?$').firstMatch(url)?[1];

class _PayHereScreen extends StatefulWidget {
  const _PayHereScreen({required this.checkout});
  final Json checkout;
  @override
  State<_PayHereScreen> createState() => _PayHereScreenState();
}

class _PayHereScreenState extends State<_PayHereScreen> {
  late final WebViewController _web;
  int _progress = 0;
  bool _done = false;
  String? _failure;

  String? get _order => widget.checkout.child('fields')?.maybe('order_id');

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) => mounted ? setState(() => _progress = p) : null,
        onWebResourceError: (e) => (e.isForMainFrame ?? false) && !_done && mounted ? setState(() => _failure = e.description) : null,
        onNavigationRequest: (request) {
          final order = _returned(request.url);
          if (order != null) {
            _leave(order);
            return NavigationDecision.prevent;
          }
          final url = Uri.tryParse(request.url);
          // Banks and wallets may open their own app to approve a payment.
          if (url != null && !const {'https', 'http', 'about', 'data', 'blob'}.contains(url.scheme)) {
            unawaited(launchUrl(url, mode: LaunchMode.externalApplication).then((_) {}, onError: (_) {}));
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
      ));
    _start();
  }

  /// PayHere is opened the way its documents ask: a form that sends itself. It comes from the website's address, the one registered with PayHere.
  void _start() {
    const escape = HtmlEscape(HtmlEscapeMode.attribute);
    final c = widget.checkout, fields = c.child('fields') ?? const {};
    final inputs = [for (final e in fields.entries) '<input type="hidden" name="${escape.convert(e.key)}" value="${escape.convert('${e.value}')}">'].join();
    unawaited(_web.loadHtmlString('<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><form id="f" method="${escape.convert(c.str('method', 'POST'))}" action="${escape.convert(c.str('url'))}">$inputs</form><script>document.getElementById("f").submit()</script>', baseUrl: context.appNow.config.site('/').toString()));
  }

  void _leave(String? order) {
    if (_done) return;
    _done = true;
    Navigator.of(context).pop(order);
  }

  @override
  Widget build(BuildContext context) => SubPage(
        title: context.t('Payment'),
        subtitle: 'PayHere',
        close: true,
        onBack: () => _leave(_order),
        body: _failure != null
            ? Problem(message: context.t("The payment page didn't open. You haven't been charged. Try again."), onRetry: () {
                setState(() => _failure = null);
                _start();
              })
            : Column(children: [
                if (_progress < 100) LinearProgressIndicator(value: _progress / 100, minHeight: 3),
                Expanded(child: WebViewWidget(controller: _web)),
              ]),
      );
}

/// Stands in for PayHere's page while the website is in test mode.
class _TestPayScreen extends StatelessWidget {
  const _TestPayScreen({required this.orderId, required this.amount});
  final String orderId;
  final int amount;

  @override
  Widget build(BuildContext context) {
    final t = context.app.t;
    const outcomes = {'successful': 'Simulate success', 'failed': 'Simulate a declined card', 'pending': 'Simulate still processing', 'cancelled': 'Simulate cancelling'};
    return SubPage(
      title: t('Test payment page'),
      close: true,
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Centered(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Note('${t('Test mode.')} ${t('No real money moves.')}', tone: Tone.warning),
            gap24,
            Text(formatLkr(amount), style: context.text.displaySmall, textAlign: TextAlign.center),
            Text(orderId, style: context.text.bodySmall, textAlign: TextAlign.center),
            gap24,
            for (final e in outcomes.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ActButton(t(e.value), look: e.key == 'successful' ? Look.filled : Look.outline, act: () async {
                  final answer = await perform(context, 'simulatePayment', {'orderId': orderId, 'outcome': e.key});
                  if (answer.ok && context.mounted) Navigator.pop(context, orderId);
                }),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// One online payment. While PayHere hasn't confirmed it, asks again for two minutes.
class PaymentScreen extends StatelessWidget {
  const PaymentScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) => SubPage(
        title: context.t('Payment'),
        body: Loaded(
          screen: 'customer/payment',
          params: {'id': orderId},
          builder: (context, data, refresh) => _Payment((data as Map).cast<String, dynamic>(), refresh),
        ),
      );
}

class _Payment extends StatefulWidget {
  const _Payment(this.payment, this.refresh);
  final Json payment;
  final Future<void> Function() refresh;
  @override
  State<_Payment> createState() => _PaymentState();
}

class _PaymentState extends State<_Payment> {
  static const _messages = {
    'successful': (Tone.success, 'Payment confirmed', "PayHere confirmed your payment. It's on your booking."),
    'failed': (Tone.danger, "The payment didn't go through", 'You can try again from your booking, with another card if needed.'),
    'cancelled': (Tone.info, 'This payment was cancelled', 'You can start again from your booking.'),
    'partially_refunded': (Tone.info, 'Partly refunded', 'Your bank may take several days to show the refund.'),
    'refunded': (Tone.info, 'Refunded', 'Your bank may take several days to show the refund.'),
    'charged_back': (Tone.danger, 'Reversed by your bank', "Your bank reversed this payment. Contact Handy Ceylon if you didn't ask for that."),
  };
  Timer? _timer;
  int _checks = 0;

  bool get _waiting => widget.payment.str('status') == 'pending';

  @override
  void initState() {
    super.initState();
    if (!_waiting) return;
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (++_checks >= 24 || !_waiting) timer.cancel();
      if (_waiting) unawaited(_check());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check({bool asked = false}) async {
    final app = context.appNow;
    final answer = await app.api.act('refreshPayment', {'orderId': widget.payment.str('id')});
    if (!mounted) return;
    if (!answer.ok && asked) say(context, answer.error ?? app.t("We couldn't check just now. Try again."));
    await widget.refresh();
    if (mounted && !_waiting) app.changed();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.payment, t = context.app.t, message = _messages[p.str('status')], rows = [
      (t('Job'), p.str('title')),
      (t('For'), t(purposeLabels[p.str('purpose')] ?? '')),
      (t('Amount'), formatLkr(p.whole('amountLkr'))),
      (t('Started'), formatDateTime(p.time('createdAt')!, t.lang)),
      if (p.whole('refundedLkr') > 0) (t('Refunded'), formatLkr(p.whole('refundedLkr'))),
      (t('Order number'), p.str('id')),
      if (p.maybe('providerPaymentId') != null) (t('PayHere reference'), p.str('providerPaymentId')),
    ];
    return RefreshIndicator(
      onRefresh: widget.refresh,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(20), children: [
        Centered(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (p.str('environment') != 'live') ...[Note('${t(p.str('environment') == 'sandbox' ? 'PayHere sandbox.' : 'Test mode.')} ${t('No real money moves.')}', tone: Tone.warning), gap16],
            if (_waiting) ...[
              Panel(
                child: Column(children: [
                  const SizedBox.square(dimension: 34, child: CircularProgressIndicator(strokeWidth: 3)),
                  gap16,
                  Text(t('Waiting for PayHere to confirm'), style: context.text.titleLarge, textAlign: TextAlign.center),
                  gap4,
                  Text(t("If you've paid, don't pay again. This usually takes a few seconds, and this page updates by itself."), style: context.text.bodyMedium, textAlign: TextAlign.center),
                  gap16,
                  ActButton(t('Check again'), look: Look.outline, icon: LucideIcons.refreshCw, act: () => _check(asked: true)),
                ]),
              ),
              gap8,
              Text(t("If you didn't pay, go back to your booking and try again."), style: context.text.bodySmall, textAlign: TextAlign.center),
            ] else if (message != null)
              Note(t(message.$3), title: t(message.$2), tone: message.$1),
            gap16,
            Panel(child: Column(children: [for (final (label, value) in rows) Row2(label, value)])),
            gap16,
            HandyButton(t('Go to the booking'), look: _waiting ? Look.outline : Look.filled, onPressed: () {
              // Usually opened from the job itself: go back there rather than opening it twice.
              Navigator.of(context).canPop() ? Navigator.of(context).pop(true) : open(context, BookingScreen(id: p.str('bookingId')));
            }),
          ]),
        ),
      ]),
    );
  }
}

/// Every online payment the person has started.
class PaymentsScreen extends StatelessWidget {
  const PaymentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.app.t;
    return SubPage(
      title: t('Payments'),
      body: PagedList(
        screen: 'customer/payments',
        header: (context, _) => Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(t('Your online payments, newest first. Cash payments are shown on each booking.'), style: context.text.bodyMedium!.copyWith(color: context.c.mutedForeground))),
        empty: EmptyState(icon: LucideIcons.wallet, title: t('No online payments yet'), body: t("When something is payable, you'll find a Pay button on the booking.")),
        item: (context, p) => Panel(
          onTap: () => open(context, PaymentScreen(orderId: p.str('id'))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.str('title'), style: context.text.titleMedium),
                Text('${t(purposeLabels[p.str('purpose')] ?? '')} · ${formatDate(p.time('createdAt')!, t.lang)}', style: context.text.bodySmall),
                gap8,
                Wrap(spacing: 8, runSpacing: 6, children: [
                  Tag(t(attemptStatusLabels[p.str('status')] ?? ''), tone: attemptStatusTones[p.str('status')] ?? Tone.neutral),
                  if (p.str('environment') != 'live') Tag(t('Test mode')),
                ]),
              ]),
            ),
            const SizedBox(width: 10),
            Text(formatLkr(p.whole('amountLkr')), style: context.text.titleMedium),
          ]),
        ),
      ),
    );
  }
}
