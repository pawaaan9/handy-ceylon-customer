import 'package:flutter/material.dart';
import 'package:handy_core/handy_core.dart';

import 'booking.dart';

/// Tells Handy Ceylon about a problem with a job, then opens the case.
Future<void> reportIssue(BuildContext context, String bookingId) async {
  final t = context.appNow.t;
  final answer = await ask(
    context,
    title: t('Report an issue'),
    intro: '${t("Only Handy Ceylon sees this. The technician isn't told that you wrote to us.")}\n\n${t("Reporting an issue doesn't cancel the job or start a refund by itself. We read it and reply on the case.")}',
    asks: [
      Ask('category', t('What is it about?'), kind: AskKind.pick, choices: [for (final e in supportCategories.entries) (value: e.key, label: t(e.value))]),
      Ask('description', t('What happened?'), kind: AskKind.area, hint: t("Include dates, amounts and what you'd like us to do. Never include card numbers or passwords."), max: 2000),
      Ask('attachments', t('Photos or PDFs (optional)'), kind: AskKind.files, folder: (uid, key) => 'evidenceDrafts/$uid/$key'),
    ],
    action: 'openCase',
    values: {'bookingId': bookingId},
    keyed: true,
    submit: t('Send to Handy Ceylon'),
  );
  if (answer != null && context.mounted) await open(context, CaseScreen(id: answer.json.str('id')));
}

/// A case in a list.
class CaseLine extends StatelessWidget {
  const CaseLine({super.key, required this.report, this.withJob = false});
  final Json report;
  final bool withJob;

  @override
  Widget build(BuildContext context) {
    final r = report, t = context.app.t;
    return InkWell(
      onTap: () => open(context, CaseScreen(id: r.str('id'))),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t(r.str('kind') == 'completion_dispute' ? 'Problem with the finished work' : supportCategories[r.str('category')] ?? ''), style: context.text.titleSmall),
              Text([if (withJob) r.str('title'), formatDate(r.time('updatedAt')!, t.lang)].join(' · '), style: context.text.bodySmall),
            ]),
          ),
          const SizedBox(width: 10),
          Tag(t(r.str('status') == 'waiting_for_customer' ? 'Waiting for your answer' : caseStatusLabels[r.str('status')] ?? ''), tone: caseStatusTones[r.str('status')] ?? Tone.neutral),
        ]),
      ),
    );
  }
}

class CasesScreen extends StatelessWidget {
  const CasesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.app.t;
    return SubPage(
      title: t('Help and support'),
      body: PagedList(
        screen: 'customer/cases',
        header: (context, _) => Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(t("Problems you've reported to Handy Ceylon, and where each one stands."), style: context.text.bodyMedium!.copyWith(color: context.c.mutedForeground))),
        empty: EmptyState(icon: LucideIcons.lifeBuoy, title: t('Nothing reported'), body: t('If something goes wrong with a booking, a payment or a technician, open the booking and choose “Report an issue”.')),
        item: (context, r) => Panel(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), child: CaseLine(report: r, withJob: true)),
      ),
    );
  }
}

class CaseScreen extends StatelessWidget {
  const CaseScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) => Loaded(
        screen: 'customer/case',
        params: {'id': id},
        frame: (context, state) => SubPage(title: context.t('Support case'), body: state),
        builder: (context, data, refresh) {
          final r = (data as Map).cast<String, dynamic>(), t = context.app.t, dispute = r.str('kind') == 'completion_dispute';
          return SubPage(
            title: t('Support case'),
            subtitle: r.str('title'),
            body: RefreshIndicator(
              onRefresh: refresh,
              child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(20, 18, 20, 32), children: [
                Centered(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (dispute && r.str('status') != 'resolved') ...[
                      Note(t("The technician can put it right and ask you to check again, or you can confirm the job on its booking page. If you can't agree, Handy Ceylon decides."), title: t('The job stays open until this is settled')),
                      gap12,
                    ],
                    CaseThread(report: r),
                    gap8,
                    Text(t(dispute ? 'The technician sees everything here too.' : "Between you and Handy Ceylon. The technician can't see it."), style: context.text.bodySmall),
                    gap16,
                    HandyButton(t('Go to the booking'), look: Look.outline, onPressed: () => open(context, BookingScreen(id: r.str('bookingId')))),
                    if ((r.child('allowed') ?? const {}).flag('withdraw')) ...[
                      gap8,
                      HandyButton(t("I don't need help any more"), look: Look.plain, onPressed: () => ask(context, title: t('Close this case?'), intro: t("We'll stop looking into it. You can always open a new case."), action: 'withdrawCase', values: {'caseId': r.str('id')}, submit: t('Close the case'))),
                    ],
                  ]),
                ),
              ]),
            ),
          );
        },
      );
}
