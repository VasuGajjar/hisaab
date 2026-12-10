// Onboarding: a progress bar of five dashes, the step, and its buttons.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/onboarding/view_models/onboarding_cubit.dart';
import 'package:tracker/ui/onboarding/widgets/onboarding_steps.dart';
import 'package:tracker/ui/onboarding/widgets/step_dots.dart';

/// Five steps: value → SMS rationale → notifications → reminder time → banks.
/// ponytail: the notifications step only advances; POST_NOTIFICATIONS comes
/// with the capture notification.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<OnboardingCubit>();
    return BlocBuilder<OnboardingCubit, OnboardingState>(
      builder: (context, s) {
        final (body, actions) = switch (s.step) {
          0 => valueStep(context, s),
          1 => smsStep(context, s),
          2 => notificationsStep(context, s),
          3 => reminderStep(context, s),
          _ => banksStep(context, s),
        };
        return PopScope(
          canPop: s.step == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) cubit.back();
          },
          child: Scaffold(
            body: Ambient(
              child: SafeArea(
                child: Column(
                  children: [
                    SizedBox(
                      height: 48,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 24, right: 8),
                        child: Row(
                          children: [
                            StepDots(s.step),
                            const Spacer(),
                            if (s.step == 2) TextButton(onPressed: cubit.next, child: const Text('Skip')),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: SingleChildScrollView(
                          key: ValueKey(s.step),
                          padding: EdgeInsets.fromLTRB(s.step == 4 ? 16 : 24, 8, s.step == 4 ? 16 : 24, 16),
                          child: body,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 4,
                        children: actions,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
