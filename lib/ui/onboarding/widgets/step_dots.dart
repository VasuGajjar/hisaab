// Onboarding's progress: one dash per step, the current one longer.
import 'package:flutter/material.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/onboarding/view_models/onboarding_cubit.dart';

/// Onboarding's five step dashes.
class StepDots extends StatelessWidget {
  const StepDots(this.at, {super.key});
  final int at;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Step ${at + 1} of ${OnboardingState.steps}',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        for (var i = 0; i < OnboardingState.steps; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: i == at ? 28 : 16,
            height: 4,
            decoration: BoxDecoration(
              color: i == at ? context.hc.ink : context.hc.line,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
      ],
    ),
  );
}
