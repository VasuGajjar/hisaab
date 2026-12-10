// Navigation: which cubit each page gets, and how pages are pushed.
//
// Each route is a page wrapped in the BlocProvider that builds its cubit from
// the repositories above the app. A page's widget is built once, when it is
// pushed, so its cubit is made once and closed with the page.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/ui/analyse/view_models/analyse_cubit.dart';
import 'package:tracker/ui/analyse/view_models/analyse_filters.dart';
import 'package:tracker/ui/analyse/widgets/analyse_screen.dart';
import 'package:tracker/ui/onboarding/view_models/onboarding_cubit.dart';
import 'package:tracker/ui/onboarding/widgets/onboarding_screen.dart';
import 'package:tracker/ui/core/ui/snack.dart';
import 'package:tracker/ui/dashboard/view_models/dashboard_cubit.dart';
import 'package:tracker/ui/dashboard/widgets/dashboard_screen.dart';
import 'package:tracker/ui/settings/view_models/about_cubit.dart';
import 'package:tracker/ui/settings/view_models/accounts_cubit.dart';
import 'package:tracker/ui/settings/view_models/banks_cubit.dart';
import 'package:tracker/ui/settings/view_models/categories_cubit.dart';
import 'package:tracker/ui/settings/view_models/rules_cubit.dart';
import 'package:tracker/ui/settings/view_models/settings_cubit.dart';
import 'package:tracker/ui/settings/view_models/tags_cubit.dart';
import 'package:tracker/ui/settings/widgets/about_screen.dart';
import 'package:tracker/ui/settings/widgets/accounts_screen.dart';
import 'package:tracker/ui/settings/widgets/banks_screen.dart';
import 'package:tracker/ui/settings/widgets/categories_screen.dart';
import 'package:tracker/ui/settings/widgets/rules_screen.dart';
import 'package:tracker/ui/settings/widgets/settings_screen.dart';
import 'package:tracker/ui/settings/widgets/tags_screen.dart';

abstract final class Routes {
  static Widget analyse({Set<String> cats = const {}, AnalyseView view = AnalyseView.list}) => BlocProvider(
    create: (c) => AnalyseCubit(c.read(), c.read(), cats: cats, view: view),
    child: const AnalyseScreen(),
  );

  static Widget onboarding() => BlocProvider(
    create: (c) => OnboardingCubit(c.read(), c.read(), c.read(), c.read()),
    child: const OnboardingScreen(),
  );

  static Widget dashboard() => BlocProvider(
    create: (c) => DashboardCubit(c.read(), c.read(), c.read(), c.read()),
    child: const DashboardScreen(),
  );

  static Widget settings() => BlocProvider(
    create: (c) => SettingsCubit(c.read(), c.read(), c.read(), c.read(), c.read()),
    child: const SettingsScreen(),
  );

  static Widget about() =>
      BlocProvider(create: (c) => AboutCubit(c.read(), c.read(), c.read()), child: const AboutScreen());

  static Widget banks() => BlocProvider(create: (c) => BanksCubit(c.read()), child: const BanksScreen());

  static Widget categories() => BlocProvider(create: (c) => CategoriesCubit(c.read()), child: const CategoriesScreen());

  static Widget tags() => BlocProvider(create: (c) => TagsCubit(c.read()), child: const TagsScreen());

  static Widget rules() => BlocProvider(create: (c) => RulesCubit(c.read(), c.read()), child: const RulesScreen());

  static Widget accounts() => BlocProvider(create: (c) => AccountsCubit(c.read()), child: const AccountsScreen());
}

/// Pushes [page].
Future<T?> go<T>(BuildContext context, Widget page) =>
    Navigator.push<T>(context, MaterialPageRoute(builder: (_) => page));

/// Replaces the page on top with [page].
Future<T?> replace<T>(BuildContext context, Widget page) =>
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => page));

/// Clears every page and starts again at [page].
void restart(BuildContext context, Widget page) =>
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => page), (_) => false);

/// Pushes a full-screen page that pops with a message, shown as a snackbar.
Future<void> openPage(BuildContext context, Widget page) async {
  final msg = await Navigator.of(context).push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => page));
  if (msg != null && context.mounted) toast(context, msg);
}
