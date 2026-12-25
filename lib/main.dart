import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:handy_core/handy_core.dart';

import 'src/links.dart';
import 'src/tabs.dart';

void main() => runHandyApp(kind: AppKind.customer, welcome: welcome, home: (_) => const CustomerTabs(), pageFor: customerPage);

Widget welcome(BuildContext context) => WelcomeScreen(
      start: context.t('Help at home,'),
      end: context.t('right now.'),
      body: context.t('Verified plumbers, electricians, cleaners and more. You approve every price before work starts.'),
      picture: SvgPicture.asset('packages/handy_core/assets/images/living-room.svg', fit: BoxFit.fitWidth),
    );
