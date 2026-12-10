// What goes in each slot of the Entry page. A slot builder gets the state
// and, where choosing finishes the item, [EntryDone] to hand the result to.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/chips.dart';
import 'package:tracker/ui/core/ui/controls.dart';
import 'package:tracker/ui/core/ui/dialog.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/money.dart';
import 'package:tracker/ui/core/ui/text_input.dart';
import 'package:tracker/ui/entry/view_models/entry_cubit.dart';
import 'package:tracker/ui/entry/widgets/amount_field.dart';
import 'package:tracker/ui/entry/widgets/sms_card.dart';
import 'package:tracker/ui/settings/widgets/category_sheets.dart';
import 'package:tracker/utils/format.dart';

/// Called when an item is dealt with: the page pops, or the queue moves on.
typedef EntryDone = void Function(EntryResult result);

/// Slot: attention. A note about what's unusual here.
Widget? entryAttention(BuildContext context, EntryState s, EntryDone onDone) {
  final t = s.t, cubit = context.read<EntryCubit>();
  void resolve(DupChoice r) {
    if (cubit.resolve(r) case final done?) onDone(done);
  }

  switch (s.mode) {
    case EntryMode.gaps:
      return const HBanner(
        tone: BannerTone.err,
        icon: Icons.help_outline_rounded,
        title: 'Payee and direction not found',
        text: 'Say which way the money went and who it was.',
      );
    case EntryMode.credit when s.match != null:
      final mt = s.match!;
      return HBanner(
        tone: BannerTone.ok,
        icon: Icons.undo_rounded,
        title: 'Looks like a refund',
        text: 'Same payee and amount as your ${mt.name} spend on ${dowDayMon(mt.when)}.',
      );
    case EntryMode.dup:
      final undo = [('Undo', cubit.undoDup)];
      if (s.dup == DupChoice.merged) {
        return HBanner(tone: BannerTone.ok, icon: Icons.check_rounded, title: 'Merged · counted once', actions: undo);
      }
      if (s.dup == DupChoice.kept) {
        return HBanner(tone: BannerTone.info, icon: Icons.check_rounded, title: 'Kept both payments', actions: undo);
      }
      final f = s.first;
      final mins = f == null ? 0 : t!.when.difference(f.when).inMinutes.abs();
      final sameRef = f != null && f.ref.isNotEmpty && f.ref == t!.ref;
      return HBanner(
        tone: BannerTone.warn,
        icon: Icons.content_copy_rounded,
        title: 'Same payment, reported twice?',
        text:
            '${t!.sender} sent the same amount${sameRef ? ' and UPI Ref' : ''} '
            '${mins == 0 ? 'in the same minute' : '$mins minute${mins == 1 ? '' : 's'} later'}.',
        actions: [('Keep both', () => resolve(DupChoice.kept)), ('Merge into one', () => resolve(DupChoice.merged))],
      );
    default:
      return null;
  }
}

/// Typed in: cash, or which account (a UPI payment the bank sent no SMS for).
class PaidWith extends StatelessWidget {
  const PaidWith(this.s, {super.key});
  final EntryState s;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<EntryCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        FieldLabel(s.income || (s.t?.inflow ?? false) ? 'Received in' : 'Paid from'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in s.accounts)
              HChip(
                a.label,
                kind: !s.cash && s.account == a.id ? ChipKind.sel : ChipKind.plain,
                onTap: () => cubit.payWith(cash: false, account: a.id),
              ),
            HChip('Cash', kind: s.cash ? ChipKind.sel : ChipKind.plain, onTap: () => cubit.payWith(cash: true)),
            HChip(
              s.accounts.isEmpty ? 'Bank account' : 'Another account',
              kind: !s.cash && s.account == null ? ChipKind.sel : ChipKind.plain,
              onTap: () => cubit.payWith(cash: false),
            ),
          ],
        ),
      ],
    );
  }
}

Future<void> _pickWhen(BuildContext context, EntryState s) async {
  final cubit = context.read<EntryCubit>();
  final d = await showDatePicker(
    context: context,
    firstDate: DateTime(2000),
    lastDate: s.now,
    initialDate: s.day,
    helpText: 'When was it?',
  );
  if (d == null || !context.mounted) return;
  cubit.setWhen(d);
  final v = await showTimePicker(context: context, initialTime: s.time);
  if (v != null) cubit.setWhen(d, v);
}

/// Slot: the amount, and the facts that aren't on an SMS.
List<Widget> entryFacts(BuildContext context, EntryState s) {
  final hc = context.hc, t = s.t, cubit = context.read<EntryCubit>(), m = s.mode;
  if (m == EntryMode.manual) {
    return [
      Seg<bool>(
        label: 'Money in or out',
        value: s.income,
        options: const [(false, '↑ Out', null), (true, '↓ In', null)],
        onChanged: cubit.setIncome,
      ),
      AmountField(onChanged: cubit.setTyped, income: s.income),
      Center(
        child: FChip(
          '${dayName(s.day, s.now)} · ${hm12(s.time.hour, s.time.minute)}',
          leading: Icons.calendar_today_outlined,
          onTap: () => _pickWhen(context, s),
        ),
      ),
      PaidWith(s),
      InkField(
        label: s.income ? 'Received from' : 'Paid to',
        hint: s.income ? 'Optional · e.g. Acme Ltd' : 'Optional · e.g. vada pav stall',
        onChanged: cubit.setName,
      ),
    ];
  }
  final amount = Center(
    child: Semantics(
      label: '${t!.inflow ? 'Received' : 'Paid'} ${rupees(t.paise)}',
      excludeSemantics: true,
      child: Column(
        spacing: 2,
        children: [
          AmountText(t.paise, size: AmtSize.xl, color: t.inflow && m != EntryMode.gaps ? hc.down : null),
          Text(
            m == EntryMode.gaps
                ? 'Unclear · ${dowDayMon(t.when)}, ${time12(t.when)}'
                : '${t.inflow ? '↓ In' : '↑ Out'} · ${dowDayMon(t.when)}, ${time12(t.when)}',
            style: T.s.copyWith(color: hc.muted),
          ),
        ],
      ),
    ),
  );
  if (t.manual) {
    return [
      amount,
      PaidWith(s),
      InkField(label: t.inflow ? 'Received from' : 'Paid to', initial: t.name, onChanged: cubit.setName),
    ];
  }
  return [
    amount,
    if (m == EntryMode.gaps)
      Seg<bool>(
        label: 'Direction',
        value: s.out,
        options: const [(true, '↑ Paid out', null), (false, '↓ Received', null)],
        onChanged: cubit.setOut,
      ),
    if (m != EntryMode.dup)
      InkField(
        label: m == EntryMode.gaps ? (s.out ? 'Paid to' : 'Received from') : (t.inflow ? 'From' : 'Paid to'),
        hint: m == EntryMode.gaps ? 'Who was it?' : t.name,
        initial: m == EntryMode.gaps ? s.name : t.name,
        onChanged: cubit.setName,
      ),
  ];
}

/// Asks for one new tag.
Future<String?> askTag(BuildContext context) async {
  final v = (await askText(context, 'New tag', [('Tag', 'e.g. office')]))?.first.toLowerCase() ?? '';
  return v.isEmpty ? null : v;
}

/// Money in: what is this money?
class MoneyChoices extends StatelessWidget {
  const MoneyChoices(this.s, {super.key});
  final EntryState s;

  @override
  Widget build(BuildContext context) {
    final t = s.t!, mt = s.match, cubit = context.read<EntryCubit>();
    final options = [
      if (mt != null)
        (
          'refund',
          'Refund of ${mt.name} · ${dayMon(mt.when)}',
          'Nets ${rupees(t.paise, dec: false)} out of ${mt.cat?.full ?? 'your spend'}',
        ),
      ('moneyBack', 'Money back from someone', 'A split or repayment, not income'),
      ('income', 'Income', 'Salary, interest, cashback'),
      ('ignore', 'Not related', 'Leave it out of totals'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        const FieldLabel('What is this money', trailing: 'pick one'),
        CardGroup([
          for (final (k, l1, l2) in options)
            Semantics(
              inMutuallyExclusiveGroup: true,
              checked: s.money == k,
              child: Li(
                title: l1,
                sub: l2,
                onTap: () => cubit.setMoney(k),
                trailing: SizedBox(
                  width: 22,
                  child: s.money == k ? Icon(Icons.check_rounded, color: context.hc.accent) : null,
                ),
              ),
            ),
        ]),
      ],
    );
  }
}

/// Slot: what it means to you.
List<Widget> entryDetails(BuildContext context, EntryState s, EntryDone onDone) {
  final hc = context.hc, t = s.t, cubit = context.read<EntryCubit>(), m = s.mode;
  final sugg = s.suggestions, hint = s.categoryHint;
  final remember = s.canRemember;

  return [
    if (m == EntryMode.credit) MoneyChoices(s),
    if (m == EntryMode.manual && s.income)
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          const FieldLabel('What is it'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, _) in incomeKinds)
                HChip(label, kind: s.kind == label ? ChipKind.sel : ChipKind.plain, onTap: () => cubit.setKind(label)),
            ],
          ),
        ],
      ),
    if (s.picksCategory)
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          FieldLabel('Category', trailing: hint.isEmpty ? null : hint),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in s.categoryOrder)
                HChip(
                  c.short,
                  cat: c,
                  why: sugg[c],
                  kind: s.selected.contains(c) ? ChipKind.sel : (sugg.containsKey(c) ? ChipKind.sugg : ChipKind.plain),
                  onTap: () {
                    if (cubit.pick(c) case final done?) onDone(done);
                  },
                ),
              HChip('New', kind: ChipKind.add, icon: Icons.add_rounded, onTap: () => editCategory(context, null)),
            ],
          ),
          if (s.selected.length > 1 && s.paise > 0)
            Text('${rupees(s.paise)} counts in full under each.', style: T.s.copyWith(color: hc.muted)),
        ],
      ),
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        const FieldLabel('Tags'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tag in {...s.tags, ...s.tagsInUse})
              HChip(
                '# $tag',
                kind: s.tags.contains(tag) ? ChipKind.tagSel : ChipKind.tag,
                onTap: () => cubit.toggleTag(tag),
              ),
            HChip(
              'New tag',
              kind: ChipKind.add,
              icon: Icons.add_rounded,
              onTap: () async {
                final tag = await askTag(context);
                if (tag != null) cubit.addTag(tag);
              },
            ),
          ],
        ),
      ],
    ),
    InkField(label: 'Note', hint: 'Add a note (optional)', initial: s.note, onChanged: cubit.setNote),
    if (remember || m == EntryMode.edit && !t!.inflow || m == EntryMode.gaps)
      CardGroup([
        if (remember)
          SwitchRow(
            title: 'Remember for ${s.payee}',
            sub: s.selected.isEmpty
                ? 'Your pick becomes the 1-tap choice'
                : (s.remember ? 'Next time ${s.selected.single.full} is 1 tap' : 'Ask again next time'),
            value: s.remember,
            onChanged: cubit.setRemember,
          ),
        if (m == EntryMode.edit && !t!.inflow)
          SwitchRow(
            title: 'Reimbursable',
            sub: s.reimb ? 'Kept out of spend until paid back' : 'Keep out of my spend until paid back',
            value: s.reimb,
            onChanged: cubit.setReimb,
          ),
        if (m == EntryMode.gaps)
          SwitchRow(
            title: 'Learn this message format',
            sub: s.learn
                ? 'Read${s.bank.isEmpty ? '' : ' ${s.bank}'} SMS like this by itself'
                : 'Ask me again next time',
            value: s.learn,
            onChanged: cubit.setLearn,
          ),
      ]),
  ];
}

/// Slot: what the SMS said.
Widget? entrySms(EntryState s) {
  final t = s.smsSource;
  return t == null || t.manual ? null : SmsCard(s);
}

Future<void> _delete(BuildContext context, EntryState s, EntryDone onDone) async {
  final t = s.t!, cubit = context.read<EntryCubit>();
  final sure = await confirm(
    context,
    title: t.manual ? 'Delete this payment?' : 'Delete this SMS payment?',
    text: t.manual
        ? 'It leaves every total. Undo brings it back.'
        : 'It leaves every total and its raw SMS is deleted. To keep it but not count it, use Not an expense.',
    action: 'Delete',
    danger: true,
  );
  if (!sure || !context.mounted) return;
  onDone(cubit.delete());
}

/// Slot: the quiet actions at the end.
List<Widget> entryFooter(BuildContext context, EntryState s, EntryDone onDone) {
  final hc = context.hc, t = s.t, cubit = context.read<EntryCubit>(), m = s.mode;
  return [
    // In the queue there's no Save in the bar: a category tap files and moves on.
    if (s.inQueue && !s.ready)
      SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: s.missing == null ? () => onDone(cubit.save()) : null,
          child: Text(s.missing ?? 'Save & next'),
        ),
      ),
    if (t != null && m != EntryMode.manual)
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((m == EntryMode.capture || m == EntryMode.edit || m == EntryMode.dup) &&
              t.status != TxnStatus.ignored &&
              !t.inflow)
            TextLink('Not an expense', () => onDone(cubit.notExpense())),
          TextLink(
            t.status == TxnStatus.unread ? 'Delete this SMS' : 'Delete this payment',
            () => _delete(context, s, onDone),
            color: hc.up,
          ),
        ],
      ),
  ];
}
