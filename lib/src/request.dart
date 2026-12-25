import 'dart:async';

import 'package:flutter/material.dart';
import 'package:handy_core/handy_core.dart';

import 'booking.dart';
import 'home.dart';
import 'technicians.dart';

/// One request: who has answered, what they offer, and what was asked for.
class RequestScreen extends StatelessWidget {
  const RequestScreen({super.key, required this.id, this.sent = false});
  final String id;

  /// Straight after sending it.
  final bool sent;

  @override
  Widget build(BuildContext context) => Loaded(
        screen: 'customer/request',
        params: {'id': id},
        frame: (context, state) => SubPage(title: context.t('Request'), body: state),
        builder: (context, data, refresh) => _RequestPage(data: (data as Map).cast<String, dynamic>(), refresh: refresh, sent: sent),
      );
}

class _RequestPage extends StatelessWidget {
  const _RequestPage({required this.data, required this.refresh, required this.sent});
  final Json data;
  final Future<void> Function() refresh;
  final bool sent;

  @override
  Widget build(BuildContext context) {
    final t = context.app.t, r = data.child('request')!, status = r.str('status'), open_ = status == 'open';
    final offers = data.list('offers'), quotations = data.list('quotations');
    return SubPage(
      title: t('Request'),
      subtitle: t(r.str('serviceName')),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(20, 18, 20, 36), children: [
          Centered(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (sent) ...[Note(t("We'll notify you as soon as someone answers."), title: t('Your request is sent'), tone: Tone.success), gap16],
              _status(context, r),
              if (r.maybe('bookingId') != null) ...[gap12, HandyButton(t('Open the booking page for this job'), trailing: LucideIcons.arrowRight, onPressed: () => open(context, BookingScreen(id: r.str('bookingId'))))],
              if (open_ && r.str('mode') == 'quote_visit') ..._offers(context, r, offers),
              if (open_ && r.str('mode') == 'quote_online') ..._quotations(context, r, quotations),
              gap16,
              RequestDetails(request: r),
              if (data.list('updates').isNotEmpty) ...[gap12, UpdatesFold(updates: data.list('updates'))],
              if (r.flag('canCancel')) ...[
                gap24,
                HandyButton(
                  t('Cancel request'),
                  look: Look.danger,
                  onPressed: () => ask(
                    context,
                    title: t('Cancel this request?'),
                    intro: t("Technicians will no longer see it. This can't be undone, but you can always create a new request."),
                    asks: [
                      Ask('reason', t('Reason'), kind: AskKind.pick, choices: [for (final e in cancellationReasons.entries) (value: e.key, label: t(e.value))]),
                      Ask('note', t('Note (optional)'), kind: AskKind.area, max: 300),
                    ],
                    action: 'cancelServiceRequest',
                    values: {'requestId': r.str('id')},
                    submit: t('Cancel request'),
                    look: Look.danger,
                  ),
                ),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _status(BuildContext context, Json r) {
    final t = context.app.t, c = context.c, status = r.str('status'), waiting = status == 'open';
    final trade = t(r.str('categoryName')).toLowerCase(), district = t(r.str('district')), available = data.maybeWhole('available');
    final heading = !waiting
        ? t(requestStatusLabels[status] ?? '')
        : t(switch (r.str('mode')) { 'urgent' => 'Waiting for a technician to accept', 'quote_visit' => 'Collecting visit offers', _ => 'Collecting quotations' });
    final who = !waiting || available == null
        ? null
        : r.str('mode') == 'urgent'
            ? available == 0
                ? t('No verified {tradeName} technicians covering {district} are online right now. Your request stays open, and technicians will see it when they come online.', {'tradeName': trade, 'district': district})
                : t.n(available, '{n} verified {tradeName} technician is online in {district} now and can see your request.', '{n} verified {tradeName} technicians are online in {district} now and can see your request.', {'tradeName': trade, 'district': district})
            : available == 0
                ? t('No verified {tradeName} technicians cover {district} yet. Your request stays open in case one joins.', {'tradeName': trade, 'district': district})
                : t.n(available, '{n} verified {tradeName} technician covers {district} and can respond.', '{n} verified {tradeName} technicians cover {district} and can respond.', {'tradeName': trade, 'district': district});
    final cancelled = r.child('cancellation');
    const white = Colors.white;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: waiting || status == 'assigned' ? c.brand : (context.isDark ? c.muted : c.navy), borderRadius: BorderRadius.circular(Corners.large)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (waiting) Padding(padding: const EdgeInsets.only(right: 12), child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: c.highlight, backgroundColor: Colors.white24))),
          Expanded(child: Text(heading, style: context.text.titleLarge!.copyWith(color: white))),
        ]),
        gap8,
        Text(r.str('title'), style: context.text.titleMedium!.copyWith(color: white)),
        if (who != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(who, style: context.text.bodyMedium!.copyWith(color: white.withValues(alpha: 0.9)))),
        if (waiting) Padding(padding: const EdgeInsets.only(top: 6), child: Text(t("Open until {expiresAt}. We'll notify you, and this page updates when someone responds.", {'expiresAt': formatDateTime(r.time('expiresAt')!, t.lang)}), style: context.text.bodySmall!.copyWith(color: white.withValues(alpha: 0.8)))),
        if (cancelled != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text([t(cancellationLabels[cancelled.str('reason')] ?? ''), if (cancelled.maybe('note') != null) cancelled.str('note')].join('\n'), style: context.text.bodyMedium!.copyWith(color: white.withValues(alpha: 0.9))),
          ),
        if (waiting)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: TextLink(t('See and compare the technicians who cover this service'), color: c.highlight, onTap: () => open(context, TechniciansScreen(categoryId: r.str('categoryId'), serviceId: r.str('serviceId')))),
          ),
      ]),
    );
  }

  List<Widget> _offers(BuildContext context, Json r, List<Json> offers) {
    final t = context.app.t;
    return [
      SectionTitle(t('Visit offers ({count})', {'count': offers.length})),
      if (offers.isEmpty)
        Panel(child: EmptyState(icon: LucideIcons.calendarSearch, title: t('No visit offers yet'), body: t('Technicians who cover your area will offer a visit fee and times. New offers appear here by themselves.')))
      else ...[
        Text(t("Compare each technician's visit fee, available times and profile. After the visit they send an itemized repair quotation for you to approve."), style: context.text.bodyMedium!.copyWith(color: context.c.mutedForeground)),
        gap12,
        for (final o in offers) Padding(padding: const EdgeInsets.only(bottom: 12), child: _OfferCard(requestId: r.str('id'), offer: o)),
      ],
    ];
  }

  List<Widget> _quotations(BuildContext context, Json r, List<Json> quotations) {
    final t = context.app.t;
    return [
      SectionTitle(t('Quotations ({count})', {'count': quotations.length})),
      if (quotations.isEmpty)
        Panel(child: EmptyState(icon: LucideIcons.fileSearch, title: t('No quotations yet'), body: t('Technicians who cover your area will quote from your description, photos and measurements. New quotations appear here by themselves.')))
      else ...[
        Text(t('Each technician quoted privately from your description, photos and measurements. Selecting one confirms the job at that price for the stated scope.'), style: context.text.bodyMedium!.copyWith(color: context.c.mutedForeground)),
        gap12,
        for (final q in quotations) Padding(padding: const EdgeInsets.only(bottom: 12), child: _RemoteQuotation(quotation: q)),
      ],
    ];
  }
}

/// A technician who has answered, with their photo and rating; opens their profile.
class PersonRow extends StatelessWidget {
  const PersonRow({super.key, required this.technician, this.trailing, this.size = 50});
  final Json? technician;
  final Widget? trailing;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tech = technician, t = context.app.t, name = tech?.str('displayName') ?? t('Technician');
    return InkWell(
      onTap: tech == null ? null : () => open(context, TechnicianScreen(id: tech.str('uid'), hire: false)),
      borderRadius: BorderRadius.circular(14),
      child: Row(children: [
        Avatar(name: name, photo: tech?.maybe('photoURL'), size: size),
        const SizedBox(width: 13),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            VerifiedName(name, verified: tech?.flag('verified') ?? false),
            if (tech != null) RatingLine(average: tech.number('ratingAverage'), count: tech.whole('ratingCount'), jobs: tech.whole('completedJobs')),
          ]),
        ),
        if (trailing != null) Padding(padding: const EdgeInsets.only(left: 12), child: trailing!),
      ]),
    );
  }
}

class _OfferCard extends StatefulWidget {
  const _OfferCard({required this.requestId, required this.offer});
  final String requestId;
  final Json offer;
  @override
  State<_OfferCard> createState() => _OfferCardState();
}

class _OfferCardState extends State<_OfferCard> {
  int? _chosen;

  @override
  Widget build(BuildContext context) {
    final o = widget.offer, t = context.app.t, visits = o.list('proposedVisits'), fee = o.whole('inspectionFeeLkr'), ready = o.str('status') == 'pending';
    final name = o.child('technician')?.str('displayName') ?? t('Technician');
    final chosen = _chosen ?? (visits.length == 1 ? 0 : null);
    return Panel(
      selected: chosen != null && _chosen != null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PersonRow(
          technician: o.child('technician'),
          trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(feeText(context, fee), style: context.text.titleLarge),
            Text(t('Visit fee'), style: context.text.bodySmall),
          ]),
        ),
        if (o.maybe('message') != null) ...[gap12, Text('“${o.str('message')}”', style: context.text.bodyMedium)],
        gap16,
        Text(t('Visit times offered'), style: context.text.titleSmall),
        gap8,
        Chips<int>(choices: [for (final (i, v) in visits.indexed) (value: i, label: '${formatShortDay(v.str('date'), t.lang)} · ${t(shortTimeSlotLabels[v.str('timeSlot')] ?? '')}')], chosen: {if (chosen != null) chosen}, onTap: ready ? (i) => setState(() => _chosen = i) : (_) {}),
        gap16,
        if (ready)
          Row(children: [
            if (o.maybe('conversationId') != null) ...[
              SquareButton(LucideIcons.messageCircle, label: t('Message'), onPressed: () => open(context, ChatScreen(id: o.str('conversationId')))),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: HandyButton(t('Book visit'), onPressed: () async {
                if (chosen == null) return say(context, t('Choose one of the visit times first.'));
                final answer = await ask(
                  context,
                  title: t('Book a visit with {technicianName}?', {'technicianName': name}),
                  intro: [
                    '${t('Visit time')}: ${slotText(context, visits[chosen])}',
                    '${t('Visit fee')}: ${feeText(context, fee)}',
                    t('This covers the visit and inspection only — repairs are quoted separately after the inspection, and nothing starts until you approve that quotation.'),
                    t("Other technicians' offers will be closed."),
                  ].join('\n\n'),
                  action: 'selectVisitOffer',
                  values: {'requestId': widget.requestId, 'technicianId': o.str('technicianId'), 'visit': {'date': visits[chosen].str('date'), 'timeSlot': visits[chosen].str('timeSlot')}, 'inspectionFeeLkr': fee},
                  submit: t('Book visit'),
                );
                if (answer != null && context.mounted) unawaited(goToBooking(context, answer));
              }),
            ),
          ])
        else
          Text(t(o.str('status') == 'selected' ? 'You chose this offer.' : "This offer can't be selected right now."), style: context.text.bodySmall),
      ]),
    );
  }
}

/// Choosing someone turns the request into a job: the request's page is replaced by the job's.
Future<void> goToBooking(BuildContext context, Answer answer) => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => BookingScreen(id: answer.json.str('bookingId'))));

class _RemoteQuotation extends StatelessWidget {
  const _RemoteQuotation({required this.quotation});
  final Json quotation;

  @override
  Widget build(BuildContext context) {
    final q = quotation, t = context.app.t, ready = q.str('status') == 'submitted', total = formatLkr(q.whole('totalLkr'));
    final name = q.child('technician')?.str('displayName') ?? t('Technician');
    final hours = q.maybeWhole('estimatedDurationHours');
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PersonRow(
          technician: q.child('technician'),
          trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(total, style: context.text.titleLarge),
            if (hours != null) Text(t.n(hours, 'About {n} hour', 'About {n} hours'), style: context.text.bodySmall),
          ]),
        ),
        gap12,
        QuotationCard(quotation: q, open: false),
        gap12,
        if (ready)
          Row(children: [
            if (q.maybe('conversationId') != null) ...[
              SquareButton(LucideIcons.messageCircle, label: t('Message'), onPressed: () => open(context, ChatScreen(id: q.str('conversationId')))),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: HandyButton(t('Select this quotation'), onPressed: () async {
                final answer = await ask(
                  context,
                  title: t("Select {technicianName}'s quotation?", {'technicianName': name}),
                  intro: [
                    t('Selecting it confirms the job at {total} for the scope described in the quotation.', {'total': total}),
                    t('If the technician finds different conditions on site, they must send a revised quotation with a reason, and no extra paid work happens until you approve it.'),
                    t('Other quotations will be closed.'),
                  ].join('\n\n'),
                  action: 'selectRemoteQuotation',
                  values: {'quotationId': q.str('id')},
                  submit: t('Confirm job at {total}', {'total': total}),
                );
                if (answer != null && context.mounted) unawaited(goToBooking(context, answer));
              }),
            ),
          ])
        else
          Text(t(q.str('status') == 'expired' ? 'This quotation expired. Message {name} to ask for a new one.' : quotationStatusLabels[q.str('status')] ?? '', {'name': name}), style: context.text.bodySmall),
      ]),
    );
  }
}

/// What was asked for, folded away under a job.
class RequestDetails extends StatelessWidget {
  const RequestDetails({super.key, required this.request, this.folded = false});
  final Json request;
  final bool folded;

  @override
  Widget build(BuildContext context) {
    final r = request, t = context.app.t, address = r.child('address');
    final lines = [
      Detail(t('Description'), r.str('description')),
      Detail(t('Booking type'), t(modeLabels[r.str('mode')] ?? '')),
      Detail(t('Urgency'), t(urgencyLabels[r.str('urgency')] ?? '')),
      Detail(t('Preferred time'), scheduleText(context, r.child('preferredSchedule'))),
      Detail(t('Requested'), formatDateTime(r.time('createdAt')!, t.lang)),
      Detail(t('Measurements'), r.maybe('measurements')),
      Detail(t('Site details'), r.maybe('siteConditions')),
      if (address != null) Detail(t('Address'), addressText(t, address)),
      Detail(t('Access instructions'), r.maybe('accessInstructions')),
      if (r.list('attachments').isNotEmpty) ...[Text(t('Photos & videos'), style: context.text.bodySmall), gap8, RequestMedia(files: r.list('attachments'))],
    ];
    return Panel(
      padding: EdgeInsets.fromLTRB(16, folded ? 2 : 16, 16, folded ? 2 : 16),
      child: folded
          ? Fold(title: t('Your request'), children: lines)
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text(t('The job'), style: context.text.titleLarge), gap12, ...lines]),
    );
  }
}

/// Every request the person has sent.
class RequestsList extends StatelessWidget {
  const RequestsList({super.key, required this.onNew});
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) => PagedList(
        screen: 'customer/requests',
        padding: const EdgeInsets.fromLTRB(20, 26, 20, 32),
        empty: EmptyState(icon: LucideIcons.clipboardList, title: context.t('No requests yet'), body: context.t('Describe a job once and verified technicians near you can respond.'), action: context.t('Request a service'), onAction: onNew),
        item: (context, r) => RequestCard(request: r),
      );
}
