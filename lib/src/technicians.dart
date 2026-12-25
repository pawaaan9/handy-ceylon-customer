import 'package:flutter/material.dart';
import 'package:handy_core/handy_core.dart';

import 'new_request.dart';

const maxCompare = 3;

/// Verified technicians for a service, near a place, on a day: only what they and their customers have said about them.
class TechniciansScreen extends StatefulWidget {
  const TechniciansScreen({super.key, this.categoryId, this.serviceId, this.filtering = false});
  final String? categoryId, serviceId;

  /// Opens the filters at once.
  final bool filtering;
  @override
  State<TechniciansScreen> createState() => _TechniciansScreenState();
}

class _TechniciansScreenState extends State<TechniciansScreen> {
  late Map<String, String?> _filters = {'category': widget.categoryId, 'service': widget.serviceId};
  final _picked = <String>{};

  @override
  void initState() {
    super.initState();
    if (widget.filtering) WidgetsBinding.instance.addPostFrameCallback((_) => _choose());
  }

  void _set(Map<String, String?> change) => setState(() {
        _filters = {..._filters, ...change};
        _picked.clear();
      });

  Future<void> _choose() async {
    final answer = await context.appNow.readCatalogue();
    if (!mounted) return;
    if (!answer.ok) return say(context, answer.error ?? '');
    final next = await showModalBottomSheet<Map<String, String?>>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => _FilterSheet(filters: _filters));
    if (next != null && mounted) _set(next);
  }

  void _request() => open(context, NewRequestScreen(categoryId: _filters['category'], serviceId: _filters['service']), modal: true);

  @override
  Widget build(BuildContext context) {
    final c = context.c, t = context.app.t;
    return WithCatalogue(
      waiting: SheetPage(top: const SizedBox(height: 60), body: const Waiting()),
      builder: (context, catalogue) {
        final category = catalogue.category(_filters['category']), service = catalogue.service(_filters['service']);
        final area = _filters['area'], date = _filters['date'];
        final what = service != null ? t(service.str('name')) : category != null ? t(category.str('name')) : t('All services');
        final chips = <Widget>[
          PickChip(t('Online now'), on: _filters['availability'] == 'online', onTap: () => _set({'availability': _filters['availability'] == 'online' ? null : 'online'})),
          if (category != null)
            PickChip(service == null ? t('Service') : t(service.str('name')), on: service != null, icon: LucideIcons.chevronDown, onTap: () async {
              final picked = await pickFrom<String>(context, title: t('Service'), choices: [(value: '', label: t('All services')), for (final s in catalogue.servicesOf(category.str('id'))) (value: s.str('id'), label: t(s.str('name')))], value: _filters['service'] ?? '');
              if (picked != null) _set({'service': picked.isEmpty ? null : picked});
            }),
          PickChip(area == null ? t('District') : t(area), on: area != null, icon: LucideIcons.chevronDown, onTap: () async {
            final picked = await pickFrom<String>(context, title: t('Service area'), choices: [(value: '', label: t('All districts')), for (final d in districts) (value: d, label: t(d))], value: area ?? '');
            if (picked != null) _set({'area': picked.isEmpty ? null : picked});
          }),
          if (date != null) PickChip(formatShortDay(date, t.lang), on: true, onTap: () => _set({'date': null})),
        ];
        return SheetPage(
          backdrop: const Streets(),
          topPadding: const EdgeInsets.fromLTRB(16, 14, 16, 34),
          top: Material(
            color: c.card,
            elevation: context.isDark ? 0 : 6,
            shadowColor: Colors.black38,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Row(children: [
                RoundButton(LucideIcons.chevronLeft, label: t('Back'), onPressed: () => Navigator.of(context).maybePop()),
                Icon(category == null ? LucideIcons.users : categoryIcon(category.maybe('icon')), size: 20, color: c.primary),
                const SizedBox(width: 10),
                Expanded(child: Text([what, if (area != null) t(area)].join(' · '), style: context.text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
                RoundButton(LucideIcons.slidersHorizontal, label: t('Filters'), back: c.primary, front: c.onPrimary, onPressed: _choose),
              ]),
            ),
          ),
          bottom: BottomBar(
            child: Row(children: [
              if (_picked.length > 1) ...[
                Expanded(flex: 2, child: HandyButton(t('Compare ({count})', {'count': _picked.length}), look: Look.outline, onPressed: () => open(context, CompareScreen(ids: _picked.toList(), filters: _filters)))),
                const SizedBox(width: 10),
              ],
              Expanded(flex: 3, child: HandyButton(t('Request a service'), trailing: LucideIcons.arrowRight, onPressed: _request)),
            ]),
          ),
          body: Column(children: [
            const SizedBox(height: 10),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: c.input, borderRadius: BorderRadius.circular(2))),
            Expanded(
              child: PagedList(
                screen: 'customer/technicians',
                params: _filters,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                header: (context, answer) {
                  final found = answer.list('items').length, all = answer.maybe('nextAfter') == null;
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Expanded(child: Text(category == null ? t('Verified technicians') : t(category.str('name')), style: context.text.titleLarge)),
                      if (all && found > 0) Text(t.n(found, '{n} technician', '{n} technicians'), style: context.text.bodySmall),
                    ]),
                    gap12,
                    SingleChildScrollView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, child: Row(children: [for (final chip in chips) Padding(padding: const EdgeInsets.only(right: 8), child: chip)])),
                    gap16,
                  ]);
                },
                empty: EmptyState(icon: LucideIcons.userSearch, title: t('No technicians match these filters'), body: t('Try a wider area, another date, or clear the availability filter.')),
                item: (context, tech) => TechnicianRow(
                  technician: tech,
                  picked: _picked.contains(tech.str('uid')),
                  onPick: () => setState(() {
                    final uid = tech.str('uid');
                    if (!_picked.remove(uid)) {
                      if (_picked.length == maxCompare) return say(context, t('You can compare up to {max} technicians.', {'max': maxCompare}));
                      _picked.add(uid);
                    }
                  }),
                  onTap: () => open(context, TechnicianScreen(id: tech.str('uid'), categoryId: _filters['category'], serviceId: _filters['service'])),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }
}

/// A technician in the list: tinted and outlined when picked for comparing.
class TechnicianRow extends StatelessWidget {
  const TechnicianRow({super.key, required this.technician, required this.onTap, this.picked = false, this.onPick});
  final Json technician;
  final VoidCallback onTap;
  final bool picked;
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final tech = technician, t = context.app.t, fee = tech.maybeWhole('baseVisitFeeLkr');
    return Panel(
      selected: picked,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Avatar(name: tech.str('displayName'), photo: tech.maybe('photoURL'), size: 54, online: tech.flag('online')),
        const SizedBox(width: 13),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            VerifiedName(tech.str('displayName'), verified: true),
            RatingLine(average: tech.number('ratingAverage'), count: tech.whole('ratingCount'), jobs: tech.whole('completedJobs')),
            const SizedBox(height: 2),
            Text([placeText(context, tech), if (tech.whole('yearsOfExperience') > 0) t.n(tech.whole('yearsOfExperience'), '{n} year’s experience', '{n} years’ experience')].join(' · '), style: context.text.bodySmall),
            if (fee != null) ...[gap8, Text(t('Usual visit fee: {fee}', {'fee': fee == 0 ? t('Free') : formatLkr(fee)}), style: context.text.titleSmall)],
          ]),
        ),
        if (onPick != null) RoundButton(picked ? LucideIcons.circleCheckBig : LucideIcons.scale, label: t(picked ? 'Remove from comparison' : 'Compare'), front: picked ? context.c.primary : context.c.mutedForeground, onPressed: onPick),
      ]),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.filters});
  final Map<String, String?> filters;
  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final Map<String, String?> _f = {...widget.filters};

  @override
  Widget build(BuildContext context) {
    final t = context.app.t, catalogue = context.app.catalogue!;
    void set(String key, String value) => setState(() {
          _f[key] = value.isEmpty ? null : value;
          if (key == 'category') _f['service'] = null;
        });
    final places = [(value: '', label: t('All districts')), for (final d in districts) (value: d, label: t(d))];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('Filters'), style: context.text.headlineSmall),
        gap16,
        PickField<String>(label: t('Category'), choices: [(value: '', label: t('All services')), for (final c in catalogue.categories) (value: c.str('id'), label: t(c.str('name')))], value: _f['category'] ?? '', onChanged: (v) => set('category', v)),
        if (_f['category'] != null)
          PickField<String>(label: t('Service'), choices: [(value: '', label: t('All services')), for (final s in catalogue.servicesOf(_f['category'])) (value: s.str('id'), label: t(s.str('name')))], value: _f['service'] ?? '', onChanged: (v) => set('service', v)),
        PickField<String>(label: t('Service area'), hint: t('Where the job is.'), choices: places, value: _f['area'] ?? '', onChanged: (v) => set('area', v)),
        PickField<String>(label: t('Based in'), choices: places, value: _f['base'] ?? '', onChanged: (v) => set('base', v)),
        Labelled(label: t('Works on'), child: DayStrip(value: _f['date'], first: colomboToday(), last: addDays(colomboToday(), 60), onChanged: (v) => set('date', v == _f['date'] ? '' : v))),
        SwitchLine(label: t('Online now'), body: t('Ready for urgent jobs'), value: _f['availability'] == 'online', onChanged: (on) => set('availability', on ? 'online' : '')),
        gap16,
        Row(children: [
          Expanded(child: HandyButton(t('Clear'), look: Look.outline, onPressed: () => Navigator.pop(context, <String, String?>{for (final k in const ['category', 'service', 'area', 'base', 'date', 'availability']) k: null}))),
          const SizedBox(width: 10),
          Expanded(flex: 2, child: HandyButton(t('Show technicians'), onPressed: () => Navigator.pop(context, _f))),
        ]),
      ]),
    );
  }
}

/// One technician's verified profile and reviews.
class TechnicianScreen extends StatelessWidget {
  const TechnicianScreen({super.key, required this.id, this.categoryId, this.serviceId, this.hire = true});
  final String id;
  final String? categoryId, serviceId;

  /// Offers to send a request: not when the person is already dealing with this technician.
  final bool hire;

  @override
  Widget build(BuildContext context) => Loaded(
        screen: 'customer/technician',
        params: {'id': id},
        frame: (context, state) => SubPage(title: context.t('Technician profile'), body: state),
        builder: (context, data, refresh) => WithCatalogue(waiting: SubPage(title: context.t('Technician profile'), body: const Waiting()), builder: (context, catalogue) => _page(context, (data as Map).cast<String, dynamic>(), catalogue, refresh)),
      );

  Widget _page(BuildContext context, Json data, Catalogue catalogue, Future<void> Function() refresh) {
    final t = context.app.t, tech = data.child('technician')!, reviews = data.child('reviews');
    final fee = tech.maybeWhole('baseVisitFeeLkr'), hours = tech.child('workingHours'), km = tech.maybeWhole('travelRadiusKm');
    final chosen = tech.child('servicesByCategory') ?? const {}, rating = reviews?.child('rating'), items = (reviews?.child('page') ?? const {}).list('items');
    const white = Colors.white;
    return BrandPage(
      onRefresh: refresh,
      backdrop: const Streets(height: 320),
      navigator: hire ? BottomBar(child: HandyButton(t('Request a service'), trailing: LucideIcons.arrowRight, onPressed: () => open(context, NewRequestScreen(categoryId: categoryId ?? tech.strings('categoryIds').firstOrNull, serviceId: serviceId), modal: true))) : null,
      top: Column(children: [
        Align(alignment: Alignment.centerLeft, child: RoundButton(LucideIcons.chevronLeft, label: t('Back'), back: Colors.white24, front: white, onPressed: () => Navigator.of(context).maybePop())),
        Avatar(name: tech.str('displayName'), photo: tech.maybe('photoURL'), size: 96, ring: context.c.highlight),
        gap12,
        Text(tech.str('displayName'), textAlign: TextAlign.center, style: context.text.headlineSmall!.copyWith(color: white)),
        gap4,
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(LucideIcons.shieldCheck, size: 16, color: white), const SizedBox(width: 6), Flexible(child: Text(t('Verified by Handy Ceylon'), style: context.text.bodyMedium!.copyWith(color: white)))]),
        gap4,
        RatingLine(average: tech.number('ratingAverage'), count: tech.whole('ratingCount'), jobs: tech.whole('completedJobs'), color: white.withValues(alpha: 0.88)),
      ]),
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (tech.flag('online')) Tag(t('Online now for urgent jobs'), tone: Tone.success, icon: LucideIcons.zap),
          Tag(placeText(context, tech), icon: LucideIcons.mapPin),
          if (tech.whole('yearsOfExperience') > 0) Tag(t.n(tech.whole('yearsOfExperience'), '{n} year’s experience', '{n} years’ experience'), icon: LucideIcons.briefcase),
        ]),
        if (tech.maybe('bio') != null) ...[SectionTitle(t('About#technician')), Text(tech.str('bio'), style: context.text.bodyLarge)],
        SectionTitle(t('Services')),
        for (final id in tech.strings('categoryIds'))
          Builder(builder: (context) {
            final category = catalogue.category(id), only = [for (final s in (chosen[id] is List ? chosen[id] as List : const [])) if (catalogue.service('$s') != null) t(catalogue.service('$s')!.str('name'))];
            return category == null ? const SizedBox.shrink() : IconLine(categoryIcon(category.maybe('icon')), '${t(category.str('name'))} — ${only.isEmpty ? t('All services in this category') : only.join(', ')}', strong: false, color: context.c.foreground);
          }),
        if (tech.strings('skills').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Wrap(spacing: 7, runSpacing: 7, children: [for (final s in tech.strings('skills')) Tag(s, tone: Tone.brand)])),
        SectionTitle(t('Good to know')),
        Detail(t('Usual visit fee'), fee == null ? null : t('{baseVisitFee} — each offer states the actual fee.', {'baseVisitFee': fee == 0 ? t('Free') : formatLkr(fee)})),
        Detail(t('Service area'), [tech.strings('serviceDistricts').map(t.call).join(', '), if (km != null) t('Travels up to {travelRadiusKm} km from {city}.', {'travelRadiusKm': km, 'city': tech.str('city')})].where((v) => v.isNotEmpty).join('\n')),
        Detail(t('Usual working hours'), tech.strings('workingDays').isEmpty ? null : '${daysText(t, tech.strings('workingDays'))}${hours == null ? '' : ' · ${formatHour(hours.str('start'), t.lang)} – ${formatHour(hours.str('end'), t.lang)}'}'),
        Detail(t('Languages'), tech.strings('languages').map((l) => t(languageLabels[l] ?? l)).join(', ')),
        Detail(t('Training and qualifications'), tech.maybe('qualifications')),
        Detail(t('Certifications'), [for (final c in tech.list('certifications')) [c.str('name'), if (c.maybe('issuer') != null) c.str('issuer'), if (c.maybeWhole('year') != null) '${c.whole('year')}'].join(' · ')].join('\n')),
        Text(t("Handy Ceylon checked this technician's identity documents before approving them. Qualifications are as the technician described them."), style: context.text.bodySmall),
        SectionTitle(t('Reviews')),
        if (rating == null)
          Text(t("We couldn't load reviews. Refresh the page to try again."), style: context.text.bodyMedium)
        else if (rating.whole('count') == 0)
          Text(t('No reviews yet.'), style: context.text.bodyMedium!.copyWith(color: context.c.mutedForeground))
        else ...[
          RatingSummary(rating: rating),
          gap16,
          for (final r in items.take(5)) Padding(padding: const EdgeInsets.only(bottom: 10), child: ReviewCard(review: r)),
          if (items.length > 5 || (reviews!.child('page') ?? const {}).maybe('nextAfter') != null) HandyButton(t('See all reviews'), look: Look.outline, onPressed: () => open(context, _AllReviews(id: id))),
        ],
        gap8,
        Text(t('Only customers who completed a booking with this technician can leave a review.'), style: context.text.bodySmall),
      ],
    );
  }
}

class _AllReviews extends StatelessWidget {
  const _AllReviews({required this.id});
  final String id;
  @override
  Widget build(BuildContext context) => SubPage(title: context.t('Reviews'), body: _Reviews(id: id));
}

class _Reviews extends StatefulWidget {
  const _Reviews({required this.id});
  final String id;
  @override
  State<_Reviews> createState() => _ReviewsState();
}

/// The profile's answer holds its reviews two levels down, so this list reads its own pages.
class _ReviewsState extends State<_Reviews> {
  final _items = <Json>[];
  String? _after, _error;
  bool _busy = false, _first = true;

  Future<void> _more() async {
    setState(() => _busy = true);
    final answer = await context.appNow.api.see('customer/technician', {'id': widget.id, 'after': _after});
    if (!mounted) return;
    setState(() {
      _busy = _first = false;
      _error = answer.ok ? null : answer.error;
      final page = answer.json.child('reviews')?.child('page') ?? const {};
      _items.addAll(page.list('items'));
      _after = page.maybe('nextAfter');
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_first && !_busy) WidgetsBinding.instance.addPostFrameCallback((_) => _more());
  }

  @override
  Widget build(BuildContext context) {
    if (_first) return const Waiting();
    if (_error != null && _items.isEmpty) return Problem(message: _error!, onRetry: _more);
    return ListView(padding: const EdgeInsets.all(20), children: [
      for (final r in _items) Centered(child: Padding(padding: const EdgeInsets.only(bottom: 10), child: SizedBox(width: double.infinity, child: ReviewCard(review: r)))),
      if (_after != null) Centered(child: HandyButton(context.t('Show more'), look: Look.outline, busy: _busy, onPressed: _more)),
    ]);
  }
}

/// Two or three technicians side by side.
class CompareScreen extends StatelessWidget {
  const CompareScreen({super.key, required this.ids, this.filters = const {}});
  final List<String> ids;
  final Map<String, String?> filters;

  @override
  Widget build(BuildContext context) => SubPage(
        title: context.t('Compare technicians'),
        bottom: BottomBar(child: HandyButton(context.t('Request a service'), trailing: LucideIcons.arrowRight, onPressed: () => open(context, NewRequestScreen(categoryId: filters['category'], serviceId: filters['service']), modal: true))),
        body: Loaded(
          screen: 'customer/compare',
          params: {'id': ids, 'date': filters['date']},
          builder: (context, data, _) => WithCatalogue(builder: (context, catalogue) => _table(context, listOf(data), catalogue)),
        ),
      );

  Widget _table(BuildContext context, List<Json> people, Catalogue catalogue) {
    final t = context.app.t, area = filters['area'], date = filters['date'];
    if (people.length < 2) return SingleChildScrollView(child: EmptyState(icon: LucideIcons.scale, title: t('No technicians to compare'), body: t('Some of the ones you picked are no longer listed.')));
    String yes(bool? value) => value == null ? t('Unknown') : t(value ? 'Yes' : 'No');
    final rows = <(String, String Function(Json))>[
      (t('Rating'), (p) => p.whole('ratingCount') == 0 ? t('No reviews yet') : '★ ${p.number('ratingAverage').toStringAsFixed(1)} (${p.whole('ratingCount')})'),
      (t('Jobs completed here'), (p) => p.whole('completedJobs') == 0 ? t('None yet') : '${p.whole('completedJobs')}'),
      (t('Usual visit fee'), (p) => p.maybeWhole('baseVisitFeeLkr') == null ? t('Not set') : p.whole('baseVisitFeeLkr') == 0 ? t('Free') : formatLkr(p.whole('baseVisitFeeLkr'))),
      (t('Experience'), (p) => t('{yearsOfExperience} years', {'yearsOfExperience': p.whole('yearsOfExperience')})),
      if (area != null) (t('Serves {area}', {'area': t(area)}), (p) => yes(p.strings('serviceDistricts').contains(area))),
      if (date != null) (t('Works on {value}', {'value': formatShortDay(date, t.lang)}), (p) => yes(p['worksOnDate'] as bool?)),
      (t('Online for urgent jobs'), (p) => yes(p.flag('online'))),
      (t('Based in'), (p) => placeText(context, p)),
      (t('Services'), (p) => p.strings('categoryIds').map((id) => t(catalogue.category(id)?.str('name') ?? '')).where((n) => n.isNotEmpty).join(', ')),
      (t('Service area'), (p) => p.strings('serviceDistricts').map(t.call).join(', ')),
      (
        t('Usual working hours'),
        (p) => p.child('workingHours') == null ? t('Hours not set') : '${daysText(t, p.strings('workingDays'))}\n${formatHour(p.child('workingHours')!.str('start'), t.lang)} – ${formatHour(p.child('workingHours')!.str('end'), t.lang)}'
      ),
      if (people.any((p) => p.strings('languages').isNotEmpty)) (t('Languages'), (p) => p.strings('languages').isEmpty ? t('Not set') : p.strings('languages').map((l) => t(languageLabels[l] ?? l)).join(', ')),
    ];
    return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 32), children: [
      Centered(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t("Side by side, from their verified profiles. The actual price is in each technician's offer or quotation."), style: context.text.bodyMedium!.copyWith(color: context.c.mutedForeground)),
          gap16,
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final p in people)
              Expanded(
                child: InkWell(
                  onTap: () => open(context, TechnicianScreen(id: p.str('uid'), categoryId: filters['category'], serviceId: filters['service'])),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    child: Column(children: [
                      Avatar(name: p.str('displayName'), photo: p.maybe('photoURL'), size: 64, online: p.flag('online')),
                      gap8,
                      Text(p.str('displayName'), textAlign: TextAlign.center, style: context.text.titleSmall),
                    ]),
                  ),
                ),
              ),
          ]),
          gap8,
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: context.text.bodySmall),
                  gap4,
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final p in people) Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(value(p), textAlign: TextAlign.center, style: context.text.titleSmall)))]),
                ]),
              ),
            ),
        ]),
      ),
    ]);
  }
}
