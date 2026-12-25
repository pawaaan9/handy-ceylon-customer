import 'package:flutter/material.dart';
import 'package:handy_core/handy_core.dart';

import 'addresses.dart';
import 'payments.dart';
import 'support.dart';

/// The fourth tab: the person, their places and payments, and the settings.
class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app, t = app.t, user = app.user;
    const white = Colors.white;
    return BrandPage(
      onRefresh: app.refreshUser,
      top: Row(children: [
        const PhotoEditor(size: 84, onColour: true),
        const SizedBox(width: 18),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(user.str('displayName'), style: context.text.headlineSmall!.copyWith(color: white), maxLines: 2, overflow: TextOverflow.ellipsis),
            for (final line in [user.str('email'), formatMobile(user.maybe('phoneNumber'))])
              if (line.isNotEmpty) Text(line, style: context.text.bodySmall!.copyWith(color: white.withValues(alpha: 0.85)), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]),
      children: [
        const EmailNote(),
        MenuCard([
          MenuLine(icon: LucideIcons.user, label: t('Your profile'), detail: t('Name and mobile number'), onTap: () => open(context, const ProfileScreen())),
          MenuLine(icon: LucideIcons.mapPin, label: t('Saved addresses'), onTap: () => open(context, const AddressesScreen())),
          MenuLine(icon: LucideIcons.wallet, label: t('Payments'), onTap: () => open(context, const PaymentsScreen())),
          MenuLine(icon: LucideIcons.lifeBuoy, label: t('Help and support'), onTap: () => open(context, const CasesScreen())),
        ]),
        gap12,
        MenuCard([MenuLine(icon: LucideIcons.hardHat, label: t('Work as a technician'), detail: t('Apply in the Handy Ceylon Technician app, with this same account.'))]),
        const SettingsPart(),
      ],
    );
  }
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final _name = TextEditingController(text: context.appNow.user.str('displayName')), _phone = TextEditingController(text: formatMobile(context.appNow.user.maybe('phoneNumber')));
  Map<String, String> _errors = const {};

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final app = context.appNow;
    final answer = await app.api.act('updateCustomerProfile', {'fullName': _name.text, 'phoneNumber': _phone.text});
    if (!mounted) return;
    setState(() => _errors = answer.fieldErrors);
    if (!answer.ok) return answer.fieldErrors.isEmpty ? say(context, answer.error ?? '') : null;
    await app.refreshUser();
    if (!mounted) return;
    say(context, app.t('Saved'));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.app.t;
    return SubPage(
      title: t('Your profile'),
      bottom: BottomBar(child: ActButton(t('Save changes'), act: _save)),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Centered(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Center(child: PhotoEditor()),
            gap24,
            HandyField(label: t('Full name'), controller: _name, error: _errors['fullName'], capital: TextCapitalization.words, autofill: const [AutofillHints.name]),
            HandyField(label: t('Mobile number'), controller: _phone, error: _errors['phoneNumber'], keyboard: TextInputType.phone, example: '077 123 4567', hint: t('Shared with a technician only once a booking is confirmed.'), autofill: const [AutofillHints.telephoneNumber], action: TextInputAction.done),
          ]),
        ),
      ]),
    );
  }
}
