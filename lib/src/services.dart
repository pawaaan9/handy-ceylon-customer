import 'package:flutter/material.dart';
import 'package:handy_core/handy_core.dart';

import 'new_request.dart';
import 'technicians.dart';

/// Every service, with a search over the problems they solve.
class ServicesScreen extends StatefulWidget {
  const ServicesScreen({super.key, this.search = false});
  final bool search;
  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  String _typed = '';

  @override
  Widget build(BuildContext context) => SubPage(
        title: context.t('Services'),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
            child: Centered(
              child: TextField(
                autofocus: widget.search,
                onChanged: (v) => setState(() => _typed = v.trim()),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(hintText: context.t('Search, e.g. leaking tap, AC service, sofa cleaning'), prefixIcon: Icon(LucideIcons.search, size: 20, color: context.c.mutedForeground)),
              ),
            ),
          ),
          Expanded(child: WithCatalogue(builder: _list)),
        ]),
      );

  Widget _list(BuildContext context, Catalogue catalogue) {
    final found = catalogue.search(_typed, context.t);
    final services = _typed.isEmpty ? const <Json>[] : found.services;
    if (found.categories.isEmpty && services.isEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          icon: LucideIcons.searchX,
          title: context.t('Nothing matches “{typed}”', {'typed': _typed}),
          body: context.t('Try another word, or describe the job and choose the closest service.'),
          action: context.t('Request a service'),
          onAction: () => open(context, const NewRequestScreen(), modal: true),
        ),
      );
    }
    return ListView(padding: const EdgeInsets.fromLTRB(20, 10, 20, 32), children: [
      Centered(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final s in services)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _line(context, categoryIcon(catalogue.category(s.str('categoryId'))?.maybe('icon')), context.t(s.str('name')), context.t(catalogue.category(s.str('categoryId'))?.str('name') ?? ''),
                  () => open(context, NewRequestScreen(categoryId: s.str('categoryId'), serviceId: s.str('id')), modal: true)),
            ),
          if (services.isNotEmpty && found.categories.isNotEmpty) SectionTitle(context.t('Categories'), top: 14),
          for (final c in found.categories)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _line(context, categoryIcon(c.maybe('icon')), context.t(c.str('name')), context.t(c.str('description')), () => open(context, TechniciansScreen(categoryId: c.str('id')))),
            ),
        ]),
      ),
    ]);
  }

  Widget _line(BuildContext context, IconData icon, String title, String body, VoidCallback onTap) => Panel(
        onTap: onTap,
        child: Row(children: [
          Container(width: 52, height: 52, decoration: BoxDecoration(color: context.c.accent, shape: BoxShape.circle), child: Icon(icon, size: 23, color: toneOf(context, Tone.brand).text)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: context.text.titleMedium), Text(body, style: context.text.bodySmall)])),
          const SizedBox(width: 6),
          Icon(LucideIcons.chevronRight, size: 19, color: context.c.mutedForeground),
        ]),
      );
}
