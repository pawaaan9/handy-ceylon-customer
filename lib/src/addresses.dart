import 'dart:async';

import 'package:flutter/material.dart';
import 'package:handy_core/handy_core.dart';

const maxAddresses = 10;

String addressLine(Translator t, Json a) => [a.str('houseOrBuilding'), a.str('street'), a.str('city'), t(a.str('district')), a.str('postalCode')].where((v) => v.isNotEmpty).join(', ');

/// The places technicians come to.
class AddressesScreen extends StatelessWidget {
  const AddressesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.app.t;
    void add() => open(context, const AddressForm(), modal: true);
    return SubPage(
      title: t('Saved addresses'),
      body: Loaded(
        screen: 'customer/addresses',
        builder: (context, data, refresh) {
          final all = listOf(data);
          return RefreshIndicator(
            onRefresh: refresh,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(20, 16, 20, 32), children: [
              Centered(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (all.isEmpty)
                    EmptyState(icon: LucideIcons.mapPinHouse, title: t('No saved addresses yet'), body: t('Add your home or office so booking a technician takes seconds.'), action: t('Add a new address'), onAction: add)
                  else ...[
                    Text(t('Where technicians come to work. Your default address is pre-selected when you book.'), style: context.text.bodyMedium!.copyWith(color: context.c.mutedForeground)),
                    gap16,
                    for (final a in all) Padding(padding: const EdgeInsets.only(bottom: 12), child: _card(context, a)),
                    if (all.length < maxAddresses)
                      HandyButton(t('Add a new address'), icon: LucideIcons.plus, look: Look.outline, onPressed: add)
                    else
                      Text(t("You've saved the maximum of {MAX_ADDRESSES} addresses. Delete one to add another.", {'MAX_ADDRESSES': maxAddresses}), style: context.text.bodySmall),
                  ],
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }

  Widget _card(BuildContext context, Json a) {
    final t = context.app.t;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(a.str('label'), style: context.text.titleMedium)),
          if (a.flag('isDefault')) Tag(t('Default'), tone: Tone.brand),
        ]),
        gap4,
        IconLine(LucideIcons.mapPin, addressLine(t, a)),
        IconLine(LucideIcons.user, '${a.str('recipientName')} · ${formatMobile(a.str('contactNumber'))}'),
        if (a.maybe('directions') != null) IconLine(LucideIcons.signpost, a.str('directions')),
        gap8,
        Wrap(spacing: 16, children: [
          TextLink(t('Edit'), icon: LucideIcons.pencil, onTap: () => open(context, AddressForm(address: a), modal: true)),
          if (!a.flag('isDefault')) TextLink(t('Set as default'), icon: LucideIcons.star, onTap: () => unawaited(perform(context, 'setDefaultAddress', a.str('id')))),
          TextLink(t('Delete'), icon: LucideIcons.trash2, color: context.c.destructive, onTap: () async {
            final sure = await sureAbout(context, title: t('Delete “{label}”?', {'label': a.str('label')}), body: t('You can add it again later if you need it.'), yes: t('Delete'));
            if (sure && context.mounted) await perform(context, 'deleteAddress', a.str('id'));
          }),
        ]),
      ]),
    );
  }
}

/// Adds or changes one address. Returns its id.
class AddressForm extends StatefulWidget {
  const AddressForm({super.key, this.address});
  final Json? address;
  @override
  State<AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends State<AddressForm> {
  static const _names = ['label', 'recipientName', 'contactNumber', 'houseOrBuilding', 'street', 'city', 'postalCode', 'directions'];
  late final _text = {
    for (final n in _names)
      n: TextEditingController(
        text: widget.address != null
            ? (n == 'contactNumber' ? formatMobile(widget.address!.str(n)) : widget.address!.str(n))
            : switch (n) { 'recipientName' => context.appNow.user.str('displayName'), 'contactNumber' => formatMobile(context.appNow.user.str('phoneNumber')), _ => '' },
      ),
  };
  late String? _district = widget.address?.maybe('district');
  late bool _default = widget.address?.flag('isDefault') ?? false;
  Map<String, String> _errors = {};
  String? _error;

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final app = context.appNow, place = widget.address?.child('location');
    final answer = await app.api.act(widget.address == null ? 'createAddress' : 'updateAddress', {
      if (widget.address != null) 'addressId': widget.address!.str('id'),
      for (final e in _text.entries) e.key: e.value.text,
      'district': _district ?? '',
      'latitude': place == null ? '' : '${place['lat']}',
      'longitude': place == null ? '' : '${place['lng']}',
      'makeDefault': _default,
    });
    if (!mounted) return;
    if (!answer.ok) {
      return setState(() {
        _errors = {...answer.fieldErrors};
        _error = answer.error;
      });
    }
    app.changed();
    Navigator.pop(context, answer.json.maybe('id') ?? widget.address?.str('id'));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.app.t;
    Widget field(String name, String label, {String? example, String? hint, TextInputType? keyboard, int lines = 1, int? max, TextCapitalization capital = TextCapitalization.words, Iterable<String>? autofill}) => HandyField(
          label: label, controller: _text[name]!, example: example, hint: hint, keyboard: keyboard, lines: lines, max: max, capital: capital, autofill: autofill, error: _errors[name],
          onChanged: (_) => _errors.containsKey(name) ? setState(() => _errors.remove(name)) : null,
        );
    return SubPage(
      title: t(widget.address == null ? 'Add an address' : 'Edit address'),
      close: true,
      bottom: BottomBar(child: ActButton(t('Save address'), act: _save)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
        child: Centered(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 16), child: Note(_error!, tone: Tone.danger)),
            Labelled(
              label: t('Label'),
              error: _errors['label'],
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Chips<String>(
                  choices: [for (final l in const ['Home', 'Office', "Parents' home"]) (value: t(l), label: t(l))],
                  chosen: {_text['label']!.text},
                  onTap: (v) => setState(() {
                    _text['label']!.text = v;
                    _errors.remove('label');
                  }),
                ),
                gap12,
                HandyField(label: '', controller: _text['label']!, example: t('Or your own name for it'), capital: TextCapitalization.sentences, bottom: 0, onChanged: (_) => setState(() => _errors.remove('label'))),
              ]),
            ),
            field('houseOrBuilding', t('House or building'), example: t('No. 12 or Lotus Towers, Apt 4B')),
            field('street', t('Street'), autofill: const [AutofillHints.streetAddressLine1]),
            field('city', t('City or town'), autofill: const [AutofillHints.addressCity]),
            PickField<String>(label: t('District'), choices: [for (final d in districts) (value: d, label: t(d))], value: _district, error: _errors['district'], onChanged: (v) => setState(() {
              _district = v;
              _errors.remove('district');
            })),
            field('postalCode', t('Postal code (optional)'), keyboard: TextInputType.number, max: 5),
            field('directions', t('Directions (optional)'), example: t('Landmarks, gate colour, parking or access notes'), lines: 2, max: 300, capital: TextCapitalization.sentences),
            field('recipientName', t('Recipient name'), autofill: const [AutofillHints.name]),
            field('contactNumber', t('Contact number'), keyboard: TextInputType.phone, hint: t('The technician calls this number about the visit.'), autofill: const [AutofillHints.telephoneNumber]),
            if (!(widget.address?.flag('isDefault') ?? false)) SwitchLine(label: t('Use as my default address'), value: _default, onChanged: (v) => setState(() => _default = v)),
          ]),
        ),
      ),
    );
  }
}
