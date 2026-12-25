import 'package:flutter/material.dart';
import 'package:handy_core/handy_core.dart';

import 'addresses.dart';
import 'booking.dart';
import 'new_request.dart';
import 'request.dart';
import 'services.dart';
import 'tabs.dart';
import 'technicians.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) => Loaded(
        screen: 'customer/home',
        frame: (context, state) => BrandPage(top: const _Top(home: {}), children: [const _Search(), gap16, SizedBox(height: 420, child: state)]),
        waiting: const Waiting(padding: EdgeInsets.zero),
        builder: (context, data, refresh) => _Home(home: (data as Map).cast<String, dynamic>(), refresh: refresh),
      );
}

class _Top extends StatelessWidget {
  const _Top({required this.home});
  final Json home;

  @override
  Widget build(BuildContext context) {
    final app = context.app, address = home.child('defaultAddress');
    final first = app.user.str('displayName').split(' ').first;
    final hello = switch (partOfDay()) { 'morning' => 'Good morning', 'afternoon' => 'Good afternoon', _ => 'Good evening' };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Semantics(
            button: true,
            child: InkWell(
              onTap: () => open(context, const AddressesScreen()),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(first.isEmpty ? context.t(hello) : '${context.t(hello)}, $first', style: context.text.bodySmall!.copyWith(color: Colors.white.withValues(alpha: 0.8)), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(LucideIcons.mapPin, size: 16, color: Colors.white),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        address == null ? context.t('Add your address') : '${address.str('label')} · ${address.str('city')}',
                        style: context.text.titleMedium!.copyWith(color: Colors.white),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(LucideIcons.chevronDown, size: 16, color: Colors.white),
                  ]),
                ]),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        TopIcons(onPhoto: () => CustomerTabs.go(context, 3)),
      ]),
      const SizedBox(height: 22),
      Headline(context.t('What needs'), context.t('fixing today?')),
    ]);
  }
}

class _Search extends StatelessWidget {
  const _Search();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.muted,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => open(context, const ServicesScreen(search: true)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
          child: Row(children: [
            Icon(LucideIcons.search, size: 20, color: c.mutedForeground),
            const SizedBox(width: 12),
            Expanded(child: Text(context.t('Search services'), style: context.text.bodyLarge!.copyWith(color: c.mutedForeground))),
            RoundButton(LucideIcons.slidersHorizontal, label: context.t('Find technicians'), back: c.primary, front: c.onPrimary, onPressed: () => open(context, const TechniciansScreen(filtering: true))),
          ]),
        ),
      ),
    );
  }
}

class _Home extends StatelessWidget {
  const _Home({required this.home, required this.refresh});
  final Json home;
  final Future<void> Function() refresh;

  @override
  Widget build(BuildContext context) {
    final jobs = home.list('jobs');
    final waiting = [for (final r in home.list('requests')) if (r.str('status') == 'open') r];
    return BrandPage(onRefresh: refresh, top: _Top(home: home), children: [
      const _Search(),
      gap16,
      const _Urgent(),
      if (jobs.isNotEmpty || waiting.isNotEmpty) ...[
        SectionTitle(context.t('Happening now'), action: context.t('See all'), onAction: () => CustomerTabs.go(context, 1)),
        for (final job in jobs.take(2)) Padding(padding: const EdgeInsets.only(bottom: 10), child: _Now(booking: job)),
        for (final request in waiting.take(jobs.length > 1 ? 1 : 2)) Padding(padding: const EdgeInsets.only(bottom: 10), child: RequestCard(request: request)),
      ],
      SectionTitle(context.t('Services'), action: context.t('See all'), onAction: () => open(context, const ServicesScreen())),
      const _Services(),
      SectionTitle(context.t('Get a Quote')),
      for (final (mode, title) in const [('quote_visit', 'Technician Visit'), ('quote_online', 'Quote Online')])
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Panel(
            onTap: () => open(context, NewRequestScreen(mode: mode), modal: true),
            child: Row(children: [
              Container(width: 48, height: 48, decoration: BoxDecoration(color: mode == 'quote_visit' ? context.c.sand : context.c.sky, borderRadius: BorderRadius.circular(15)), child: Icon(modeIcons[mode], size: 22, color: toneOf(context, mode == 'quote_visit' ? Tone.warning : Tone.info).text)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.t(title), style: context.text.titleMedium),
                  Text(context.t(modeDescriptions[mode]!), style: context.text.bodySmall),
                ]),
              ),
              const SizedBox(width: 8),
              Icon(LucideIcons.chevronRight, size: 19, color: context.c.mutedForeground),
            ]),
          ),
        ),
      gap8,
      Note(context.t('Your exact address is shared only with the technician you choose, and you approve every price in LKR before work starts.'), title: context.t('You stay in control'), icon: LucideIcons.shieldCheck),
    ]);
  }
}

class _Urgent extends StatelessWidget {
  const _Urgent();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    void go() => open(context, const NewRequestScreen(mode: 'urgent'), modal: true);
    return Panel(
      color: c.urgentSoft,
      outlined: false,
      onTap: go,
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.t('Something urgent?'), style: context.text.titleLarge),
            const SizedBox(height: 2),
            Text(context.t('The first available technician nearby accepts and tells you when they can arrive.'), style: context.text.bodySmall!.copyWith(color: c.foreground.withValues(alpha: 0.75))),
          ]),
        ),
        const SizedBox(width: 12),
        HandyButton(context.t('Get Help'), look: Look.urgent, expand: false, icon: LucideIcons.zap, small: true, onPressed: go),
      ]),
    );
  }
}

/// The job that's under way, with where it has got to.
class _Now extends StatelessWidget {
  const _Now({required this.booking});
  final Json booking;

  @override
  Widget build(BuildContext context) {
    final stage = booking.child('stage') ?? const {};
    return Panel(
      onTap: () => open(context, BookingScreen(id: booking.str('id'))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(booking.str('title'), style: context.text.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 10),
          Tag(context.t(bookingStatusLabels[booking.str('status')] ?? ''), tone: bookingStatusTones[booking.str('status')] ?? Tone.neutral),
        ]),
        const SizedBox(height: 11),
        StepBar(count: stage.whole('count', 1), done: stage.whole('index'), half: true),
        const SizedBox(height: 9),
        Text(stage.str('next'), style: context.text.bodySmall),
      ]),
    );
  }
}

/// Two rows of services and "More".
class _Services extends StatelessWidget {
  const _Services();

  @override
  Widget build(BuildContext context) => WithCatalogue(
        waiting: const SizedBox(height: 210),
        builder: (context, catalogue) {
          final c = context.c;
          final all = catalogue.categories, shown = all.length > 8 ? all.take(7).toList() : all;
          return LayoutBuilder(builder: (context, box) {
            final columns = box.maxWidth > 520 ? 5 : 4, width = box.maxWidth / columns;
            Widget tile(IconData icon, String label, VoidCallback onTap, {bool more = false}) => SizedBox(
                  width: width,
                  child: Semantics(
                    button: true,
                    child: InkWell(
                      onTap: onTap,
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 3),
                        child: Column(children: [
                          Container(width: 62, height: 62, decoration: BoxDecoration(color: more ? c.muted : c.accent, shape: BoxShape.circle), child: Icon(icon, size: 25, color: more ? c.foreground : toneOf(context, Tone.brand).text)),
                          const SizedBox(height: 7),
                          Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodySmall!.copyWith(color: c.foreground, fontWeight: FontWeight.w500, fontSize: 12, height: 1.25)),
                        ]),
                      ),
                    ),
                  ),
                );
            return Wrap(children: [
              for (final category in shown) tile(categoryIcon(category.maybe('icon')), context.t(category.str('name')), () => open(context, TechniciansScreen(categoryId: category.str('id')))),
              if (all.length > shown.length) tile(LucideIcons.layoutGrid, context.t('More'), () => open(context, const ServicesScreen()), more: true),
            ]);
          });
        },
      );
}

/// A request in a list. One with a job opens the job.
class RequestCard extends StatelessWidget {
  const RequestCard({super.key, required this.request});
  final Json request;

  @override
  Widget build(BuildContext context) {
    final r = request, booking = r.maybe('bookingId'), job = r.maybe('bookingStatus'), status = r.str('status');
    return Panel(
      onTap: () => open(context, booking == null ? RequestScreen(id: r.str('id')) : BookingScreen(id: booking)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 46, height: 46, decoration: BoxDecoration(color: r.str('mode') == 'urgent' ? context.c.urgentSoft : context.c.accent, borderRadius: BorderRadius.circular(14)), child: Icon(modeIcons[r.str('mode')], size: 21, color: r.str('mode') == 'urgent' ? context.c.urgent : toneOf(context, Tone.brand).text)),
        const SizedBox(width: 13),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.str('title'), style: context.text.titleMedium),
            Text('${context.t(r.str('serviceName'))} · ${placeText(context, r)}', style: context.text.bodySmall),
            gap8,
            Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (job != null) Tag(context.t(bookingStatusLabels[job] ?? ''), tone: bookingStatusTones[job] ?? Tone.neutral) else Tag(context.t(requestStatusLabels[status] ?? ''), tone: requestStatusTones[status] ?? Tone.neutral),
              Text(formatAgo(r.time('createdAt')!, context.app.t), style: context.text.bodySmall),
            ]),
          ]),
        ),
      ]),
    );
  }
}
