import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:handy_core/handy_core.dart';

import 'addresses.dart';
import 'request.dart';

const _maxDaysAhead = 60;

/// Work that is priced from its description, not from pictures; the same list as on the website, which decides.
const _photoOptional = {'drivers'};

/// Asking for a job in four short steps: the service, the problem, when and where, and a last look.
class NewRequestScreen extends StatefulWidget {
  const NewRequestScreen({super.key, this.mode, this.categoryId, this.serviceId});
  final String? mode, categoryId, serviceId;
  @override
  State<NewRequestScreen> createState() => _NewRequestScreenState();
}

class _NewRequestScreenState extends State<NewRequestScreen> {
  static const _steps = 4;

  /// The website's names for the fields, by the step they are asked in.
  static const _fieldsOf = [
    ['mode', 'categoryId', 'serviceId'],
    ['title', 'description', 'attachments', 'measurements', 'siteConditions'],
    ['urgency', 'timing', 'preferredDate', 'preferredTimeSlot', 'addressId', 'accessInstructions'],
  ];

  final _key = newKey();
  final _page = ScrollController();
  final _text = {for (final f in const ['title', 'description', 'measurements', 'siteConditions', 'accessInstructions']) f: TextEditingController()};
  late final Map<String, String?> _v = {'mode': widget.mode, 'categoryId': widget.categoryId, 'serviceId': widget.serviceId, if (widget.mode == 'urgent') 'timing': 'asap'};
  late final HandyApp _app = context.appNow;
  late final _files = Uploads(backend: _app.backend, folder: () => 'requestMedia/${_app.backend.uid}/$_key', max: 6, allowed: Allowed.media);
  List<Json>? _addresses;
  Map<String, String> _errors = {};
  String? _error;
  int _step = 0;
  bool _busy = false, _restored = false, _sent = false;

  String? get _mode => _v['mode'];
  bool get _photoNeeded => _mode == 'quote_online' && !_photoOptional.contains(_v['categoryId']);
  String get _draftName => 'draft-${_app.backend.uid}';

  @override
  void initState() {
    super.initState();
    _files.addListener(() {
      if (mounted) setState(() => _files.values.isNotEmpty ? _errors.remove('attachments') : null);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restore();
      _readAddresses();
    });
  }

  @override
  void dispose() {
    if (!_sent) _save();
    for (final c in _text.values) {
      c.dispose();
    }
    _files.dispose();
    _page.dispose();
    super.dispose();
  }

  // ── The unfinished request ──────────────────────────────────────────────

  void _save() {
    final words = {for (final e in _text.entries) if (e.value.text.trim().isNotEmpty) e.key: e.value.text};
    if (words.isEmpty) return;
    unawaited(_app.prefs.setString(_draftName, jsonEncode({'at': DateTime.now().toIso8601String(), 'v': _v, 'words': words})));
  }

  void _restore() {
    final saved = _app.prefs.getString(_draftName);
    if (saved == null) return;
    final Object? draft = jsonDecode(saved);
    if (draft is! Map) return;
    final d = draft.cast<String, dynamic>(), v = d.child('v') ?? const {};
    // Someone who picked another service, or needs help now, is asking for something else.
    if (widget.categoryId != null && widget.categoryId != v['categoryId']) return;
    if (widget.mode != null && widget.mode != v['mode']) return;
    if (DateTime.now().difference(d.time('at') ?? DateTime(2000)).inDays > 7) return;
    setState(() {
      _restored = true;
      for (final e in v.entries) {
        if (e.value is String && _v[e.key] == null) _v[e.key] = e.value as String;
      }
      for (final e in (d.child('words') ?? const {}).entries) {
        _text[e.key]?.text = '${e.value}';
      }
      final day = _v['preferredDate'];
      if (day != null && day.compareTo(colomboToday()) < 0) _v['preferredDate'] = null;
    });
  }

  void _startOver() {
    unawaited(_app.prefs.remove(_draftName));
    setState(() {
      _restored = false;
      for (final c in _text.values) {
        c.clear();
      }
      _files.clear();
      _v
        ..clear()
        ..addAll({'mode': widget.mode, 'categoryId': widget.categoryId, 'serviceId': widget.serviceId, if (widget.mode == 'urgent') 'timing': 'asap'});
      _useDefaultAddress();
      _step = 0;
    });
  }

  Future<void> _readAddresses() async {
    final answer = await _app.api.see('customer/addresses');
    if (!mounted) return;
    setState(() {
      _addresses = answer.ok ? listOf(answer.data) : const [];
      if (!answer.ok) _error = answer.error;
      if (!_addresses!.any((a) => a['id'] == _v['addressId'])) _useDefaultAddress();
    });
  }

  void _useDefaultAddress() => _v['addressId'] = (_addresses?.where((a) => a.flag('isDefault')).firstOrNull ?? _addresses?.firstOrNull)?.str('id');

  // ── Moving between the steps ────────────────────────────────────────────

  void _set(String field, String? value) => setState(() {
        _v[field] = value;
        _errors.remove(field);
        if (field == 'categoryId') _v['serviceId'] = null;
        if (field == 'mode') {
          if (value == 'urgent') {
            _v['timing'] = 'asap';
            if (!const {'emergency', 'high', null}.contains(_v['urgency'])) _v['urgency'] = null;
          } else if (_v['timing'] == 'asap') {
            _v['timing'] = null;
          }
        }
      });

  /// The same rules as the website, so nobody finds out at the very end.
  Map<String, String> _check(int step) {
    final t = _app.t;
    String said(String field) => _text[field]!.text.trim();
    return switch (step) {
      0 => {
          if (_v['categoryId'] == null) 'categoryId': t('Choose a service category') else if (_v['serviceId'] == null) 'serviceId': t('Choose the service you need'),
          if (_mode == null) 'mode': t("Choose how you'd like to book"),
        },
      1 => {
          if (said('title').length < 5) 'title': t('Give the job a short title (at least 5 characters)'),
          if (said('description').length < 20) 'description': t('Describe the problem in at least 20 characters'),
          if (_photoNeeded && _files.items.isEmpty) 'attachments': t('Quote Online needs at least one photo or video so technicians can price the job.'),
        },
      2 => {
          if (_v['urgency'] == null) 'urgency': t('Choose how urgent this is'),
          if (_v['timing'] == null) 'timing': t('Choose when you need this done'),
          if (_v['timing'] == 'scheduled' && _v['preferredDate'] == null) 'preferredDate': t('Choose a preferred date'),
          if (_v['timing'] == 'scheduled' && _v['preferredTimeSlot'] == null) 'preferredTimeSlot': t('Choose a preferred time'),
          if (_v['addressId'] == null) 'addressId': t('Choose where the technician should come'),
        },
      _ => const {},
    };
  }

  void _go(int step) {
    FocusScope.of(context).unfocus();
    setState(() {
      _step = step;
      _error = null;
    });
    if (_page.hasClients) _page.jumpTo(0);
  }

  void _next() {
    final wrong = _check(_step);
    setState(() => _errors = {...wrong});
    if (wrong.isNotEmpty) return say(context, wrong.values.first);
    _save();
    _go(_step + 1);
  }

  void _back() => _step == 0 ? Navigator.of(context).pop() : _go(_step - 1);

  Future<void> _send() async {
    final t = _app.t;
    if (_files.busy) return say(context, t('Wait for your files to finish uploading.'));
    if (_files.failed) return say(context, t("Some files didn't upload. Try them again or remove them."));
    setState(() {
      _busy = true;
      _error = null;
    });
    final answer = await _app.api.act('createServiceRequest', {
      'submissionKey': _key,
      for (final f in const ['mode', 'categoryId', 'serviceId', 'addressId', 'urgency', 'timing']) f: _v[f] ?? '',
      'preferredDate': _v['timing'] == 'scheduled' ? _v['preferredDate'] ?? '' : '',
      'preferredTimeSlot': _v['timing'] == 'scheduled' ? _v['preferredTimeSlot'] ?? '' : '',
      for (final e in _text.entries) e.key: e.value.text,
      'attachments': _files.values,
    });
    if (!mounted) return;
    if (answer.ok) {
      _sent = true;
      await _app.prefs.remove(_draftName);
      _app.changed();
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => RequestScreen(id: answer.json.str('id'), sent: true)));
      return;
    }
    final at = _fieldsOf.indexWhere((fields) => answer.fieldErrors.keys.any((k) => fields.contains(k.split('.').first)));
    setState(() {
      _busy = false;
      _errors = {for (final e in answer.fieldErrors.entries) e.key.split('.').first: e.value};
      if (at >= 0) _step = at;
      _error = answer.error;
    });
    if (_page.hasClients) _page.jumpTo(0);
  }

  // ── The page ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final t = context.app.t;
    final titles = [t('What do you need?'), t('Describe the problem'), t('When and where'), t('Check and send')];
    final day = _v['preferredDate'], slot = _v['preferredTimeSlot'];
    final timed = _step == 2 && _v['timing'] == 'scheduled' && day != null;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (left, _) => left ? null : _back(),
      child: WithCatalogue(
        waiting: SubPage(title: t('New request'), close: true, body: const Waiting()),
        builder: (context, catalogue) {
          final service = catalogue.service(_v['serviceId']);
          return SubPage(
            title: t('New request'),
            subtitle: service == null ? null : t(service.str('name')),
            close: _step == 0,
            onBack: _back,
            bottom: BottomBar(
              label: timed && slot != null ? t(shortTimeSlotLabels[slot]!) : null,
              value: timed ? formatShortDay(day, t.lang) : null,
              child: _step < _steps - 1 ? HandyButton(t('Continue'), trailing: LucideIcons.arrowRight, onPressed: _next) : HandyButton(t(_busy ? 'Sending request…' : 'Submit request'), busy: _busy, onPressed: _busy ? null : _send),
            ),
            body: SingleChildScrollView(
              controller: _page,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
              child: Centered(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  StepBar(count: _steps, done: _step + 1),
                  gap16,
                  Text(titles[_step], style: context.text.headlineSmall),
                  Text(t('Step {step} of {count}', {'step': _step + 1, 'count': _steps}), style: context.text.bodySmall),
                  gap16,
                  if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 16), child: Note(_error!, tone: Tone.danger)),
                  if (_restored && _step == 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Note(t('Pick up where you left off, or start again.'), title: t('We restored your unfinished request'), icon: LucideIcons.history, action: t('Start over'), onAction: _startOver),
                    ),
                  ...switch (_step) { 0 => _service(catalogue), 1 => _problem(service), 2 => _place(), _ => _review(catalogue) },
                ]),
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _service(Catalogue catalogue) {
    final t = _app.t, services = catalogue.servicesOf(_v['categoryId']);
    return [
      PickField<String>(
        label: t('Service category'),
        placeholder: t('Select a category'),
        choices: [for (final c in catalogue.categories) (value: c.str('id'), label: t(c.str('name')))],
        value: _v['categoryId'],
        error: _errors['categoryId'],
        onChanged: (v) => _set('categoryId', v),
      ),
      if (_v['categoryId'] != null)
        Labelled(
          label: t('Which service do you need?'),
          error: _errors['serviceId'],
          child: services.isEmpty
              ? Text(t('No bookable services in {name} yet. Please choose another category.', {'name': t(catalogue.category(_v['categoryId'])?.str('name') ?? '')}), style: context.text.bodyMedium)
              : Chips<String>(choices: [for (final s in services) (value: s.str('id'), label: t(s.str('name')))], chosen: {if (_v['serviceId'] != null) _v['serviceId']!}, onTap: (v) => _set('serviceId', v)),
        ),
      if ((catalogue.service(_v['serviceId'])?.strings('requirements') ?? const []).isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Note([for (final r in catalogue.service(_v['serviceId'])!.strings('requirements')) '• ${t(r)}'].join('\n'), title: t('Please have ready'), icon: LucideIcons.listChecks),
        ),
      Labelled(
        label: t('How would you like to book?'),
        error: _errors['mode'],
        child: Column(children: [
          for (final mode in modeLabels.keys)
            Padding(padding: const EdgeInsets.only(bottom: 10), child: OptionCard(title: t(modeLabels[mode]!), body: t(modeDescriptions[mode]!), icon: modeIcons[mode], on: _mode == mode, urgent: mode == 'urgent', onTap: () => _set('mode', mode))),
        ]),
      ),
    ];
  }

  List<Widget> _problem(Json? service) {
    final t = _app.t, online = _mode == 'quote_online';
    void typed(String field) => _errors.containsKey(field) ? setState(() => _errors.remove(field)) : null;
    return [
      HandyField(label: t('Job title'), controller: _text['title']!, example: t('e.g. Kitchen sink is leaking under the cabinet'), max: 100, error: _errors['title'], capital: TextCapitalization.sentences, onChanged: (_) => typed('title')),
      HandyField(label: t('Describe the problem'), controller: _text['description']!, example: t("What's happening, when it started, what you've tried, and any brand or model details."), lines: 5, max: 2000, error: _errors['description'], onChanged: (_) => typed('description')),
      Labelled(
        label: t('Photos or videos'),
        trailing: Text(t(_photoNeeded ? 'required' : 'optional'), style: context.text.bodySmall),
        hint: t(_photoOptional.contains(_v['categoryId'])
            ? "You can add a photo of the vehicle, but you don't need one."
            : online
                ? 'Technicians price the job from these, so show the whole area and any damage clearly.'
                : 'A quick photo helps the technician bring the right tools and parts.'),
        error: _errors['attachments'],
        child: UploadTiles(uploads: _files),
      ),
      if (online) HandyField(label: t('Measurements'), controller: _text['measurements']!, example: t('e.g. Living room walls 4.2 m × 2.7 m, two coats'), hint: t('Sizes and quantities help technicians quote accurately.'), lines: 2, max: 1000, error: _errors['measurements']),
      if (_mode != 'urgent') HandyField(label: t('Site details for quoting'), controller: _text['siteConditions']!, example: t('e.g. 3rd-floor flat, no lift, street parking only, plastered brick walls'), hint: t("Visible to technicians who quote. Don't include gate codes — put those in access instructions, which only your chosen technician sees."), lines: 2, max: 500, error: _errors['siteConditions']),
    ];
  }

  List<Widget> _place() {
    final t = _app.t, urgent = _mode == 'urgent', addresses = _addresses;
    return [
      Labelled(
        label: t('How urgent is it?'),
        error: _errors['urgency'],
        hint: _v['urgency'] == null ? null : t(urgencyDescriptions[_v['urgency']]!),
        child: Chips<String>(choices: [for (final e in urgencyLabels.entries) if (!urgent || e.key == 'emergency' || e.key == 'high') (value: e.key, label: t(e.value))], chosen: {if (_v['urgency'] != null) _v['urgency']!}, onTap: (v) => _set('urgency', v)),
      ),
      Labelled(
        label: t(urgent ? 'Preferred time' : 'When would you like this done?'),
        error: _errors['timing'],
        child: urgent
            ? OptionCard(title: t('Right now'), body: t("Get Help Now visits are as soon as possible. You'll see the technician's arrival time when they accept."), icon: LucideIcons.zap, on: true, urgent: true, onTap: null)
            : Column(children: [
                OptionCard(title: t('Pick a time'), body: t('Choose a day and time of day.'), icon: LucideIcons.calendarDays, on: _v['timing'] == 'scheduled', onTap: () => _set('timing', 'scheduled')),
                gap8,
                OptionCard(title: t("I'm flexible"), body: t('Any convenient time works.'), icon: LucideIcons.leaf, on: _v['timing'] == 'flexible', onTap: () => _set('timing', 'flexible')),
              ]),
      ),
      if (_v['timing'] == 'scheduled')
        SlotPicker(day: _v['preferredDate'], slot: _v['preferredTimeSlot'], daysAhead: _maxDaysAhead, dayError: _errors['preferredDate'], slotError: _errors['preferredTimeSlot'], onDay: (v) => _set('preferredDate', v), onSlot: (v) => _set('preferredTimeSlot', v)),
      Labelled(
        label: t('Address'),
        error: _errors['addressId'],
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (addresses == null)
            const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator())
          else ...[
            if (addresses.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(t('Add the address where the technician should come.'), style: context.text.bodyMedium!.copyWith(color: context.c.mutedForeground))),
            for (final a in addresses)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OptionCard(title: a.str('label'), body: addressLine(t, a), icon: LucideIcons.mapPin, on: _v['addressId'] == a.str('id'), onTap: () => _set('addressId', a.str('id')), trailing: _v['addressId'] == a.str('id') ? Icon(LucideIcons.check, size: 19, color: context.c.primary) : null),
              ),
            if (addresses.length < maxAddresses)
              HandyButton(t('Add a new address'), look: Look.outline, icon: LucideIcons.plus, onPressed: () async {
                final id = await open<String>(context, const AddressForm(), modal: true);
                if (id == null || !mounted) return;
                await _readAddresses();
                if (mounted) _set('addressId', id);
              }),
          ],
        ]),
      ),
      HandyField(label: t('Access instructions'), controller: _text['accessInstructions']!, example: t('Gate code, parking, pets, who will let the technician in'), hint: t('Shared only with the technician assigned to this job.'), lines: 2, max: 500, error: _errors['accessInstructions']),
      Note(t('Your exact address and access instructions are shared only with the technician you choose. You approve any price in LKR before work starts.'), title: t('Your address stays private'), icon: LucideIcons.shieldCheck),
    ];
  }

  List<Widget> _review(Catalogue catalogue) {
    final t = _app.t, address = _addresses?.where((a) => a['id'] == _v['addressId']).firstOrNull;
    final when = switch (_v['timing']) { 'asap' => t('As soon as possible'), 'scheduled' => slotText(context, {'date': _v['preferredDate'], 'timeSlot': _v['preferredTimeSlot']}), _ => t('Flexible — any convenient time') };
    final videos = _files.items.where((f) => f.type.startsWith('video/')).length, photos = _files.items.length - videos;
    Widget part(int step, String title, List<Widget> lines) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [Expanded(child: Text(title, style: context.text.titleMedium)), TextLink(t('Edit'), onTap: () => _go(step))]),
              gap4,
              ...lines,
            ]),
          ),
        );
    return [
      part(0, t('Service'), [
        Detail(t('Service'), t(catalogue.service(_v['serviceId'])?.str('name') ?? '')),
        Detail(t('Booking type'), t(modeLabels[_mode] ?? '')),
      ]),
      part(1, t('Details'), [
        Detail(t('Title'), _text['title']!.text.trim()),
        Detail(t('Description'), _text['description']!.text.trim()),
        Detail(t('Photos & videos'), _files.items.isEmpty ? t('None') : [if (photos > 0) t.n(photos, '{n} photo', '{n} photos'), if (videos > 0) t.n(videos, '{n} video', '{n} videos')].join(', ')),
        if (_mode == 'quote_online') Detail(t('Measurements'), _text['measurements']!.text.trim()),
        if (_mode != 'urgent') Detail(t('Site details'), _text['siteConditions']!.text.trim()),
      ]),
      part(2, t('When and where'), [
        Detail(t('Urgency'), t(urgencyLabels[_v['urgency']] ?? '')),
        Detail(t('Preferred time'), when),
        Detail(t('Address'), address == null ? null : '${address.str('label')}\n${addressLine(t, address)}'),
        Detail(t('Contact'), address == null ? null : '${address.str('recipientName')} · ${formatMobile(address.str('contactNumber'))}'),
        Detail(t('Access instructions'), _text['accessInstructions']!.text.trim()),
      ]),
      if (_files.busy) Padding(padding: const EdgeInsets.only(bottom: 12), child: Note(t('Waiting for uploads…'), tone: Tone.neutral, icon: LucideIcons.cloudUpload)),
      Note(
        t(switch (_mode) {
          'urgent' => 'Technicians near you who are online see this at once. The first to accept shows you a fee and an arrival time, and you confirm before anyone sets off.',
          'quote_online' => _files.items.isEmpty
              ? 'Technicians send you itemized quotations. You compare them and choose one.'
              : 'Technicians send you itemized quotations from your photos. You compare them and choose one.',
          _ => 'Technicians offer you a visit fee and times. You choose one, and approve the repair price after the visit.',
        }),
        title: t('What happens next'),
      ),
    ];
  }
}
