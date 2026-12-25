import 'package:flutter/material.dart';
import 'package:handy_core/handy_core.dart';

import 'booking.dart';
import 'new_request.dart';
import 'request.dart';

/// The second tab: jobs a technician has taken on, and everything that was asked for.
class JobsPage extends StatefulWidget {
  const JobsPage({super.key});
  @override
  State<JobsPage> createState() => _JobsPageState();
}

class _JobsPageState extends State<JobsPage> {
  int _part = 0;
  String _status = 'active';

  @override
  Widget build(BuildContext context) {
    final t = context.app.t;
    void ask() => open(context, const NewRequestScreen(), modal: true);
    const groups = {'active': 'In progress', 'completed': 'Completed', 'cancelled': 'Cancelled', 'all': 'All'};
    return SheetPage(
      top: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(t('My jobs'), style: context.text.headlineMedium!.copyWith(color: Colors.white))),
          RoundButton(LucideIcons.plus, label: t('New request'), back: Colors.white, front: HandyColors.light.brand, onPressed: ask),
        ]),
        gap16,
        Segments(labels: [t('Bookings'), t('Requests')], current: _part, onTap: (i) => setState(() => _part = i)),
      ]),
      body: _part == 1
          ? RequestsList(onNew: ask)
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 0, 4),
                child: Centered(child: SizedBox(width: double.infinity, child: Chips<String>(scroll: true, choices: [for (final e in groups.entries) (value: e.key, label: t(e.value))], chosen: {_status}, onTap: (v) => setState(() => _status = v)))),
              ),
              Expanded(
                child: PagedList(
                  screen: 'customer/bookings',
                  params: {'status': _status},
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
                  empty: EmptyState(
                    icon: LucideIcons.calendarCheck,
                    title: t(_status == 'all' || _status == 'active' ? 'No bookings yet' : 'Nothing here'),
                    body: t(_status == 'all' || _status == 'active' ? 'A booking starts when a technician accepts your request or you choose an offer or quotation.' : 'Try another filter.'),
                    action: _status == 'all' || _status == 'active' ? t('Request a service') : null,
                    onAction: ask,
                  ),
                  item: (context, job) => JobCard(booking: job, onTap: () => open(context, BookingScreen(id: job.str('id')))),
                ),
              ),
            ]),
    );
  }
}
