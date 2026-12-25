import 'package:flutter/material.dart';
import 'package:handy_core/handy_core.dart';

import 'payments.dart';
import 'request.dart';
import 'support.dart';

/// A job, from the technician taking it on to the review: what to do now comes first.
class BookingScreen extends StatelessWidget {
  const BookingScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) => Loaded(
        screen: 'customer/booking',
        params: {'id': id},
        frame: (context, state) => SubPage(title: context.t('Booking'), body: state),
        builder: (context, data, refresh) => _BookingPage((data as Map).cast<String, dynamic>(), refresh),
      );
}

class _BookingPage extends StatelessWidget {
  const _BookingPage(this.data, this.refresh);
  final Json data;
  final Future<void> Function() refresh;

  @override
  Widget build(BuildContext context) {
    final t = context.app.t, b = data.child('booking')!, may = b.child('allowed') ?? const {}, payment = data.child('payment');
    final tech = b.child('technician'), deciding = may.maybe('decideQuotationId'), quotations = b.list('quotations');
    final waiting = quotations.where((q) => q.str('id') == deciding).firstOrNull;
    final others = [for (final q in quotations) if (q.str('id') != deciding) q];
    final chat = b.maybe('conversationId'), cases = data.list('cases'), completions = b.list('completions');
    final money = payment == null ? Note(t("Payment details couldn't load. Refresh to try again."), tone: Tone.warning) : MoneyCard(payment: payment, actions: PayActions(payment: payment));
    // On a finished job, paying is all that's left to do. A cash payment to confirm can't wait either.
    final paying = payment?.child('pendingCash') != null || (payment?.child('payable') != null && b.str('status') == 'completed');
    final sections = <Widget>[
      StageCard(booking: b),
      if (paying) money,
      if (b.child('cancellation') != null) _cancelled(context, b),
      if (may.strings('steps').contains('confirm_visit')) _confirmVisit(context, b),
      if (waiting != null) QuotationCard(quotation: waiting, actions: _decide(context, b, waiting)),
      if (may.maybe('answerCompletionId') != null || completions.isNotEmpty) _completion(context, b, completions, may.maybe('answerCompletionId')),
      if (data.child('review') != null) _ReviewPart(bookingId: b.str('id'), review: data.child('review')!, name: tech?.str('displayName') ?? t('the technician')),
      if (tech != null) _technician(context, tech, chat),
      if (VisitCard.fits(b)) VisitCard(booking: b),
      if (!paying) money,
      if (others.isNotEmpty) ...[for (final q in others) QuotationCard(quotation: q, open: false)],
      _facts(context, b),
      if (data.child('request') != null) RequestDetails(request: data.child('request')!, folded: true),
      if (data.list('updates').isNotEmpty) UpdatesFold(updates: data.list('updates')),
      HistoryFold(booking: b),
      _help(context, b, cases),
      if (may.child('cancel') != null) CancelJob(booking: b),
    ];
    return SubPage(
      title: b.str('title'),
      subtitle: '${t(b.str('serviceName'))} · ${placeText(context, b)}',
      actions: [if (chat != null) RoundButton(LucideIcons.messageCircle, label: t('Messages'), dot: context.app.hasUnread(chat), onPressed: () => open(context, ChatScreen(id: chat)))],
      body: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(20, 18, 20, 36), children: [
          Centered(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final s in sections) Padding(padding: const EdgeInsets.only(bottom: 14), child: s)])),
        ]),
      ),
    );
  }

  Widget _cancelled(BuildContext context, Json b) {
    final t = context.app.t, c = b.child('cancellation')!, fee = b.whole('inspectionFeeLkr');
    const roles = {'customer': 'you', 'technician': 'the technician', 'admin': 'Handy Ceylon'};
    return Note(
      [c.str('reason'), if (c.flag('inspectionFeeDue')) t('The agreed {visitFeeLabel} of {inspectionFee} is due.', {'visitFeeLabel': t('Visit fee').toLowerCase(), 'inspectionFee': formatLkr(fee)})].join('\n'),
      title: t('Cancelled by {role}', {'role': t(roles[c.str('by')] ?? '')}),
      tone: Tone.neutral,
      icon: LucideIcons.circleX,
    );
  }

  Widget _confirmVisit(BuildContext context, Json b) {
    final t = context.app.t, fee = b.whole('inspectionFeeLkr'), eta = b.maybeWhole('etaMinutes');
    return Panel(
      selected: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(fee > 0 ? t('Inspection fee: {inspectionFee}', {'inspectionFee': formatLkr(fee)}) : t('Free inspection — no visit fee'), style: context.text.titleLarge),
        gap8,
        if (eta != null) IconLine(LucideIcons.clock, t('The technician can arrive in about {etaMinutes} minutes.', {'etaMinutes': eta}), color: context.c.foreground),
        IconLine(LucideIcons.fileText, t("They'll inspect and send you an itemized quotation. No repair work starts until you approve it."), color: context.c.foreground),
        if (fee > 0) IconLine(LucideIcons.shieldCheck, t("If you don't approve it, you pay only the inspection fee."), color: context.c.foreground),
        if (b.maybe('technicianMessage') != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('“${b.str('technicianMessage')}”', style: context.text.bodyMedium)),
        gap16,
        ActButton(fee > 0 ? t('Confirm visit and {inspectionFee} fee', {'inspectionFee': formatLkr(fee)}) : t('Confirm visit'), act: () => perform(context, 'bookingStep', {'bookingId': b.str('id'), 'step': 'confirm_visit'})),
      ]),
    );
  }

  Widget _decide(BuildContext context, Json b, Json q) {
    final t = context.app.t, revised = q.maybe('revisionOfQuotationId') != null, total = formatLkr(q.whole('totalLkr')), fee = b.whole('inspectionFeeLkr');
    Future<void> decide(String decision, {required String title, String? intro, String? why, String? example, required String submit, Look look = Look.filled}) => ask(
          context,
          title: title,
          intro: intro,
          asks: [if (why != null) Ask('reason', why, kind: AskKind.area, example: example, max: 500)],
          action: 'decideQuotation',
          values: {'quotationId': q.str('id'), 'decision': decision, if (why == null) 'reason': ''},
          submit: submit,
          look: look,
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HandyButton(
        t('Approve and confirm'),
        icon: LucideIcons.check,
        onPressed: () => decide(
          'approve',
          title: t(revised ? 'Approve the revised price?' : 'Approve this quotation?'),
          intro: t('Approving confirms the job at {total}. {value}', {
            'total': total,
            'value': t(revised ? 'Until you approve, the technician may not do the extra work; your earlier approved quotation stays on record.' : 'The technician starts paid work only after you approve.'),
          }),
          submit: t('Approve and confirm'),
        ),
      ),
      gap8,
      Row(children: [
        Expanded(
          child: HandyButton(t('Ask for a revision'), look: Look.outline, small: true, onPressed: () => decide('request_revision', title: t('Request a revision'), why: t('What should the technician change?'), example: t('e.g. Can you use a local brand of pipe to bring the materials cost down?'), submit: t('Request a revision'))),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: HandyButton(
            t('Reject'),
            look: Look.danger,
            small: true,
            onPressed: () => decide(
              'reject',
              title: t('Reject this quotation'),
              intro: t('Rejecting cancels the job.{value}', {'value': fee > 0 ? t(' The agreed visit fee of {inspectionFee} is still due because the technician has inspected.', {'inspectionFee': formatLkr(fee)}) : ''}),
              why: t('Why are you rejecting it?'),
              example: t('e.g. The price is more than I can spend right now.'),
              submit: t('Reject and cancel job'),
              look: Look.danger,
            ),
          ),
        ),
      ]),
    ]);
  }

  Widget _completion(BuildContext context, Json b, List<Json> completions, String? answering) {
    final t = context.app.t, disputed = b.str('status') == 'completion_disputed', price = b.maybeWhole('agreedTotalLkr'), values = {'bookingId': b.str('id'), 'completionId': answering};
    final shown = completions.where((c) => c.str('id') == answering).firstOrNull ?? completions.first;
    final earlier = [for (final c in completions) if (c.str('id') != shown.str('id')) c];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (answering != null) ...[
        Panel(
          selected: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(t(disputed ? 'Has the problem been sorted out?' : 'Is the job finished?'), style: context.text.titleLarge),
            gap4,
            Text(
              disputed
                  ? t("The technician can put it right and ask you again. If you're happy with the work now, you can confirm it here.")
                  : price != null
                      ? t('Check the work first. Confirming completes the job at the agreed {price} and makes anything left to pay due.', {'price': formatLkr(price)})
                      : t('Check the work first. Confirming completes the job and makes anything left to pay due.'),
              style: context.text.bodyMedium,
            ),
            gap16,
            HandyButton(
              t("Confirm it's finished"),
              icon: LucideIcons.circleCheckBig,
              onPressed: () => ask(context, title: t("Confirm it's finished"), intro: t("This can't be undone. You can still ask Handy Ceylon for help with the job afterwards."), action: 'confirmCompletion', values: values, submit: t('Yes, the job is finished')),
            ),
            if (!disputed) ...[
              gap8,
              HandyButton(
                t('Report a problem'),
                look: Look.danger,
                onPressed: () => ask(
                  context,
                  title: t('Report a problem'),
                  intro: t("Your technician and Handy Ceylon will both see this and any photos. The job stays open and nothing more is due until it's settled."),
                  asks: [
                    Ask('description', t("What isn't right?"), kind: AskKind.area, example: t("e.g. The new tap still drips when it's fully closed."), max: 2000),
                    Ask('attachments', t('Photos or PDFs (optional)'), kind: AskKind.files, folder: (uid, key) => 'evidenceDrafts/$uid/$key'),
                  ],
                  action: 'disputeCompletion',
                  values: values,
                  keyed: true,
                  submit: t('Send'),
                ),
              ),
            ],
          ]),
        ),
        gap12,
      ],
      if (disputed && b.maybe('disputeCaseId') != null) ...[HandyButton(t('Follow the problem you reported'), look: Look.outline, icon: LucideIcons.lifeBuoy, onPressed: () => open(context, CaseScreen(id: b.str('disputeCaseId')))), gap12],
      CompletionCard(completion: shown),
      if (earlier.isNotEmpty) Panel(padding: const EdgeInsets.symmetric(horizontal: 16), outlined: false, color: Colors.transparent, child: Fold(title: t('Earlier requests'), children: [for (final c in earlier) Padding(padding: const EdgeInsets.only(bottom: 10), child: CompletionCard(completion: c))])),
    ]);
  }

  Widget _technician(BuildContext context, Json tech, String? chat) {
    final t = context.app.t, phone = tech.maybe('phoneNumber');
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('Your technician'), style: context.text.bodySmall),
        gap8,
        PersonRow(technician: tech, trailing: Icon(LucideIcons.chevronRight, size: 19, color: context.c.mutedForeground)),
        if (chat != null || phone != null) gap12,
        if (chat != null || phone != null)
          Row(children: [
            if (chat != null) Expanded(child: HandyButton(t('Message'), look: Look.soft, icon: LucideIcons.messageCircle, onPressed: () => open(context, ChatScreen(id: chat)))),
            if (chat != null && phone != null) const SizedBox(width: 10),
            if (phone != null) Expanded(child: HandyButton(t('Call'), look: Look.soft, icon: LucideIcons.phone, onPressed: () => callNumber(context, phone))),
          ]),
      ]),
    );
  }

  Widget _facts(BuildContext context, Json b) {
    final t = context.app.t, total = b.maybeWhole('agreedTotalLkr'), eta = b.maybeWhole('etaMinutes');
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('Details'), style: context.text.titleMedium),
        gap4,
        if (b.str('mode') != 'quote_online') Row2(t(b.str('mode') == 'urgent' ? 'Inspection fee' : 'Visit fee'), feeText(context, b.whole('inspectionFeeLkr'))),
        if (total != null) Row2(t('Agreed price'), formatLkr(total)),
        if (eta != null && b.maybe('arrivedAt') == null) Row2(t('Arrival estimate'), t('About {etaMinutes} minutes after confirming', {'etaMinutes': eta})),
        Row2(t('Booking type'), t(modeLabels[b.str('mode')] ?? '')),
      ]),
    );
  }

  Widget _help(BuildContext context, Json b, List<Json> cases) {
    final t = context.app.t;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('Need help with this job?'), style: context.text.titleMedium),
        Text(t('Tell Handy Ceylon about a problem with the booking, a payment or the technician.'), style: context.text.bodySmall),
        gap8,
        for (final c in cases) CaseLine(report: c),
        gap4,
        HandyButton(t('Report an issue'), look: Look.outline, icon: LucideIcons.lifeBuoy, onPressed: () => reportIssue(context, b.str('id'))),
      ]),
    );
  }
}

/// Writing a review after the job, and changing it for a while.
class _ReviewPart extends StatelessWidget {
  const _ReviewPart({required this.bookingId, required this.review, required this.name});
  final String bookingId, name;
  final Json review;

  @override
  Widget build(BuildContext context) {
    final t = context.app.t, own = review.child('review'), until = review.time('canReviewUntil');
    List<Ask> asks([Json? old]) => [
          Ask('rating', t('Rating'), kind: AskKind.rating, initial: old == null ? null : '${old.whole('rating')}'),
          Ask('comment', t('Your review (optional)'), kind: AskKind.area, initial: old?.maybe('comment'), max: 1000, hint: t("Don't include phone numbers or addresses. Everyone can read reviews.")),
        ];
    if (own == null) {
      if (until == null) return const SizedBox.shrink();
      return Panel(
        color: context.c.sand,
        outlined: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t('How did {technicianName} do?', {'technicianName': name}), style: context.text.titleLarge),
          Text(t('Your review helps others choose. You can write one until {canReviewUntil}.', {'canReviewUntil': formatDate(until, t.lang)}), style: context.text.bodyMedium),
          gap12,
          HandyButton(t('Write a review'), icon: LucideIcons.star, onPressed: () => ask(context, title: t('How did {technicianName} do?', {'technicianName': name}), asks: asks(), action: 'submitReview', values: {'bookingId': bookingId}, submit: t('Post review'))),
        ]),
      );
    }
    final edit = own.time('editableUntil'), left = own.whole('editsLeft');
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t('Your review'), style: context.text.titleMedium),
        gap4,
        Stars(own.whole('rating'), size: 24),
        if (own.maybe('comment') != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(own.str('comment'), style: context.text.bodyLarge)),
        if (own.str('status') == 'hidden') Padding(padding: const EdgeInsets.only(top: 10), child: Note(own.str('hiddenReason'), title: t('Handy Ceylon took this review down'), tone: Tone.warning)),
        if (edit != null)
          TextLink(
            t('Change my review'),
            icon: LucideIcons.pencil,
            onTap: () => ask(
              context,
              title: t('Change your review'),
              intro: t('You can change it {value}, until {editableUntil}.', {'value': left == 1 ? t('once more') : t('{editsLeft} more times', {'editsLeft': left}), 'editableUntil': formatDate(edit, t.lang)}),
              asks: asks(own),
              action: 'editReview',
              values: {'bookingId': bookingId},
              submit: t('Save changes'),
            ),
          ),
      ]),
    );
  }
}
