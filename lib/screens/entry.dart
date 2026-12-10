// The Entry screen: one full-screen page for every add, edit and fix. A mode
// only changes what goes in each slot, never their order:
// bar · attention · amount · facts · your details · what the SMS said.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/utils/format.dart';
import 'package:tracker/config/dependencies.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/chips.dart';
import 'package:tracker/ui/core/ui/controls.dart';
import 'package:tracker/ui/core/ui/dialog.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/money.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/core/ui/receipt.dart';
import 'package:tracker/ui/core/ui/sheet.dart';
import 'package:tracker/ui/core/ui/snack.dart';
import 'package:tracker/ui/core/ui/text_input.dart';
import 'package:tracker/routing/routes.dart';
import 'package:tracker/screens/settings.dart';

enum EntryMode { capture, edit, manual, gaps, dup, credit, queue }

/// Opens whatever a tap on a transaction row should open.
Future<void> openTxn(BuildContext context, Txn t) async {
  final mode = switch (t.status) {
    TxnStatus.needs => EntryMode.capture,
    TxnStatus.filed => EntryMode.edit,
    TxnStatus.dup => EntryMode.dup,
    TxnStatus.credit => EntryMode.credit,
    TxnStatus.unread => EntryMode.gaps,
    TxnStatus.ignored => EntryMode.edit,
  };
  await openPage(context, EntrySheet(mode, t: t));
}

/// "Add": a spend or money in, cash or another account, typed in.
Future<void> addSpend(BuildContext context) => openPage(context, const EntrySheet(EntryMode.manual));

/// "Review": everything waiting, one at a time.
Future<void> openQueue(BuildContext context) => openPage(context, const EntrySheet(EntryMode.queue));

/// All categories in a sheet; pops with the picked one. For a payee rule,
/// which is one category.
Future<Cat?> pickCategory(BuildContext context, {Cat? selected}) => showHSheet<Cat>(
  context,
  (c) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Builder(
        builder: (c) {
          c.ledger; // rebuild after "New" adds a category
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              const Text('Category', style: T.h),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final cat in cats)
                    HChip(
                      cat.short,
                      cat: cat,
                      kind: cat == selected ? ChipKind.sel : ChipKind.plain,
                      onTap: () => Navigator.pop(c, cat),
                    ),
                  HChip('New', kind: ChipKind.add, icon: Icons.add_rounded, onTap: () => editCategory(c, null)),
                ],
              ),
            ],
          );
        },
      ),
    ),
  ),
);

/// "Food & dining", or "Food + Groceries" for several.
String catNames(Iterable<Cat> cs) => cs.length == 1 ? cs.single.full : cs.map((c) => c.short).join(' + ');

/// "Swiggy filed as Food & dining", plus the payee's other pending payments
/// that remembering filed with it.
String filedMsg(String name, Iterable<Cat> cs, int more) =>
    '$name filed as ${catNames(cs)}${more == 0 ? '' : ', with $more more from them'}';

/// Asks for one new tag.
Future<String?> askTag(BuildContext context) async {
  final v = (await askText(context, 'New tag', [('Tag', 'e.g. office')]))?.first.toLowerCase() ?? '';
  return v.isEmpty ? null : v;
}

/// What money in can be, typed in: (label, stored kind).
const _incomeKinds = [
  ('Salary', 'income'),
  ('Refund', 'refund'),
  ('Money back', 'moneyBack'),
  ('Interest', 'income'),
  ('Other', 'income'),
];

enum _Outcome { filed, merged, keptBoth, filled, deleted, notExpense, skipped }

typedef _Done = void Function(String msg, _Outcome o, VoidCallback undo);

class EntrySheet extends StatefulWidget {
  const EntrySheet(this.mode, {super.key, this.t});
  final EntryMode mode;

  /// The payment; null for a new one and for the queue.
  final Txn? t;

  @override
  State<EntrySheet> createState() => _EntrySheetState();
}

/// Single modes pop with a message. The queue walks the pending items as
/// they were on opening; each one leaves with Undo.
class _EntrySheetState extends State<EntrySheet> {
  List<int>? _ids;
  final _done = <(Txn, _Outcome, VoidCallback)>[];
  String? _snack;

  void _move(Txn q, _Outcome o, String msg, VoidCallback undo) => setState(() {
    _done.add((q, o, undo));
    _snack = msg;
  });

  void _undo() {
    if (_done.isEmpty) return;
    final (_, _, last) = _done.removeLast();
    setState(() {
      last();
      _snack = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.mode != EntryMode.queue) {
      return _Entry(mode: widget.mode, t: widget.t, done: (msg, _, _) => Navigator.pop(context, msg));
    }
    final s = context.ledger;
    final pending = [for (final t in s.transactions.queue()) t.id];
    final ids = _ids ??= pending;
    final seen = {for (final (t, _, _) in _done) t.id};
    // Filing a payee with remember files their later items too: those count as done.
    final left = [
      for (final id in ids)
        if (!seen.contains(id) && pending.contains(id)) id,
    ];
    final n = ids.length, idx = n - left.length;
    final q = left.isEmpty ? null : s.transactions.txn(left.first);
    if (q == null) {
      return _summary(context, n, [
        for (final id in ids)
          if (!seen.contains(id) && !pending.contains(id)) ?s.transactions.txn(id),
      ]);
    }
    return _Entry(
      key: ValueKey(q.id),
      mode: switch (q.status) {
        TxnStatus.dup => EntryMode.dup,
        TxnStatus.unread => EntryMode.gaps,
        _ => EntryMode.capture,
      },
      t: q,
      queue: (
        pos: idx + 1,
        n: n,
        skip: () => _move(q, _Outcome.skipped, '${q.name} skipped · kept for later', () {}),
        snack: _snack,
        undo: _undo,
      ),
      done: (msg, o, undo) => _move(q, o, msg, undo),
    );
  }

  /// [auto]: items filed along with an earlier one from the same payee.
  Widget _summary(BuildContext context, int n, List<Txn> auto) {
    final hc = context.hc, s = context.ledger, at = s.settings.reminderAt;
    List<Txn> by(_Outcome o) => [
      for (final (t, x, _) in _done)
        if (x == o) t,
    ];
    final filed = [...by(_Outcome.filed), ...auto], merged = by(_Outcome.merged), filled = by(_Outcome.filled);
    final ignored = by(_Outcome.notExpense), skipped = by(_Outcome.skipped), kept = by(_Outcome.keptBoth);
    final deleted = by(_Outcome.deleted);
    String names(List<Txn> ts) => ts.map((t) => t.name).join(', ');
    final rows = <(String, String)>[
      if (filed.isNotEmpty) ('${filed.length} filed', names(filed)),
      if (merged.isNotEmpty)
        (
          '${merged.length} duplicate merged',
          '${names(merged)} ${rupees(merged.first.paise, dec: false)} counted once',
        ),
      if (kept.isNotEmpty) ('${kept.length} kept as separate payments', names(kept)),
      if (filled.isNotEmpty) ('${filled.length} unreadable SMS filled in', rupees(filled.first.paise, dec: false)),
      if (deleted.isNotEmpty) ('${deleted.length} SMS deleted', rupees(deleted.first.paise, dec: false)),
      if (ignored.isNotEmpty) ('${ignored.length} not an expense', names(ignored)),
      if (skipped.isNotEmpty) ('${skipped.length} kept for later', names(skipped)),
    ];
    final sorted = n - skipped.length;
    final days = _done.map((d) => d.$1.when).toList()..sort();
    final span = days.isEmpty || sameDay(days.first, days.last) ? '' : ' from ${dow(days.first)}–${dow(days.last)}';
    return LitePage(
      bar: NavBar(
        title: 'Review',
        center: true,
        leading: IBtn(icon: Icons.close_rounded, tooltip: 'Close review', onPressed: () => Navigator.pop(context)),
        actions: [BarAction('Done', onPressed: () => Navigator.pop(context))],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(24, 16, 24, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          Row(
            spacing: 16,
            children: [
              const Seal(),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    const Text('All caught up', style: T.tl),
                    Text(
                      n == 0
                          ? 'Nothing was waiting.'
                          : skipped.isEmpty
                          ? '$n of $n sorted. Nothing$span is left without a category.'
                          : '$sorted of $n sorted. The rest wait for the next check-in.',
                      style: T.b.copyWith(color: hc.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (rows.isNotEmpty)
            HCard(
              child: Column(
                children: [
                  for (final (i, (title, sub)) in rows.indexed) ...[
                    if (i > 0) const LiDivider(),
                    Li(title: title, sub: sub),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 12),
          HBanner(
            icon: Icons.payments_outlined,
            title: 'Paid anything in cash today?',
            text: "SMS can't see cash or other-bank spends.",
            actions: [
              ('Nothing today', () => Navigator.pop(context)),
              (
                'Add cash spend',
                () {
                  final nav = Navigator.of(context)..pop();
                  addSpend(nav.overlay!.context);
                },
              ),
            ],
          ),
          if (s.settings.reminderOn)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                'Next check-in tomorrow at ${time12(DateTime(2026, 1, 1, at.hour, at.minute))}',
                textAlign: TextAlign.center,
                style: T.s.copyWith(color: hc.muted),
              ),
            ),
        ],
      ),
    );
  }
}

typedef _Queue = ({int pos, int n, VoidCallback skip, String? snack, VoidCallback undo});

enum _Dup { merged, kept }

/// One item in one mode.
class _Entry extends StatefulWidget {
  const _Entry({super.key, required this.mode, this.t, this.queue, required this.done});
  final EntryMode mode;
  final Txn? t;
  final _Queue? queue;
  final _Done done;

  @override
  State<_Entry> createState() => _EntryState();
}

class _EntryState extends State<_Entry> {
  EntryMode get m => widget.mode;
  Txn? get t => widget.t;
  bool get q => widget.queue != null;

  late final Set<Cat> _sel = switch (m) {
    EntryMode.edit when t!.status == TxnStatus.filed =>
      t!.splits.length > 1 ? {for (final (c, _) in t!.splits) c} : {?t!.cat},
    EntryMode.dup => {?catOf(context.ledger.categories.ruleOf(t!.id))},
    _ => <Cat>{},
  };

  /// The payee: as edited, or typed (fill the gaps, typed in).
  late String _name = t == null || t!.status == TxnStatus.unread ? '' : t!.name;
  late String _note = t?.note ?? '';
  late final Set<String> _tags = {...?t?.tags};
  late bool _reimb = t?.reimb ?? false;
  bool _remember = true, _learn = true, _out = true;
  _Dup? _dup;

  /// Typed in: money in, and what kind.
  bool _income = false;
  String? _kind;

  /// Typed in (added or edited): cash, else from [_account]; null = not listed.
  late bool _cash = t?.source != 'other';
  late int? _account = t?.accountId;
  String _typed = '';
  late TimeOfDay _time = TimeOfDay.fromDateTime(context.ledger.now());
  late DateTime _day = dayStart(context.ledger.now());

  /// Dup mode: the first SMS, which stays the source.
  late final Txn? _first = m == EntryMode.dup && t!.dupOf != null ? context.ledger.transactions.txn(t!.dupOf!) : null;

  /// Credit mode: the spend it refunds, linked already or likely.
  late final Txn? _match = m != EntryMode.credit
      ? null
      : t!.refundOf != null
      ? context.ledger.transactions.txn(t!.refundOf!)
      : context.ledger.transactions.refundMatch(t!);
  late String _money = t?.creditKind ?? (_match != null ? 'refund' : 'moneyBack');

  String get _payee => _name.trim().isEmpty ? t!.name : _name.trim();

  /// In the queue a category tap files the item when nothing else is missing.
  bool get _ready => switch (m) {
    EntryMode.capture => true,
    EntryMode.gaps => _out && _name.trim().isNotEmpty,
    EntryMode.dup => _dup != null,
    _ => false,
  };

  void _pick(Cat c) {
    if (q && _ready) return _save({c});
    setState(() => _sel.remove(c) || _sel.add(c));
  }

  /// Undo for [t] and, in dup mode, the first SMS too.
  VoidCallback _undoPoint(Ledger s) {
    final a = s.transactions.undoPoint(t!.id), f = _first, b = f == null ? null : s.transactions.undoPoint(f.id);
    return () {
      a();
      b?.call();
    };
  }

  void _rename(Ledger s) {
    if (_payee != t!.name) s.transactions.rename(t!.id, _payee);
  }

  /// Save's label when it can't save yet; null when it can.
  String? get _missing => switch (m) {
    EntryMode.manual =>
      amountPaise(_typed) == 0
          ? 'Enter an amount'
          : _income
          ? (_kind == null ? 'Pick what it is' : null)
          : (_sel.isEmpty ? 'Pick a category' : null),
    EntryMode.capture || EntryMode.edit => _sel.isEmpty && t!.status != TxnStatus.ignored ? 'Pick a category' : null,
    EntryMode.gaps =>
      _name.trim().isEmpty
          ? 'Add who it was'
          : _out && _sel.isEmpty
          ? 'Pick a category'
          : null,
    EntryMode.dup => _dup == null ? 'Merge or keep?' : (_sel.isEmpty ? 'Pick a category' : null),
    EntryMode.credit || EntryMode.queue => null,
  };

  void _save([Set<Cat>? only]) {
    final s = context.ledger, cats = (only ?? _sel).toList(), note = _note, tags = _tags;
    final t = this.t;
    final undo = t == null ? () {} : _undoPoint(s);
    switch (m) {
      case EntryMode.capture:
        _rename(s);
        final more = s.transactions.fileAll(t!.id, cats, remember: _remember, note: note, tags: tags);
        widget.done(filedMsg(_payee, cats, more), _Outcome.filed, undo);
      case EntryMode.edit:
        _rename(s);
        if (t!.manual) s.transactions.setPaidWith(t.id, cash: _cash, account: _account);
        final split = {for (final (c, _) in t.splits) c};
        if (cats.isEmpty || (split.length > 1 && split.length == cats.length && split.containsAll(cats))) {
          s.transactions.saveDetails(t.id, note: note, tags: tags, reimb: _reimb);
        } else {
          s.transactions.fileAll(t.id, cats, remember: _remember, note: note, tags: tags, reimb: _reimb);
        }
        widget.done('Changes saved · $_payee', _Outcome.filed, undo);
      case EntryMode.manual:
        final paise = amountPaise(_typed);
        final income = _income ? _incomeKinds.firstWhere((k) => k.$1 == _kind) : null;
        final id = s.transactions.addManual(
          paise: paise,
          cats: income == null ? cats : const [],
          income: income == null ? null : (income.$2, income.$1),
          cash: _cash,
          account: _account,
          note: note,
          payee: _name,
          at: DateTime(_day.year, _day.month, _day.day, _time.hour, _time.minute),
        );
        if (tags.isNotEmpty) s.transactions.saveDetails(id, tags: tags);
        final amt = rupees(paise, dec: paise % 100 != 0);
        widget.done(
          income != null
              ? '$amt in added · ${income.$1}'
              : '$amt ${_cash ? 'cash' : 'spend'} added · ${catNames(cats)}',
          _Outcome.filed,
          undo,
        );
      case EntryMode.gaps:
        final name = _name.trim(), amt = rupees(t!.paise, dec: t.paise % 100 != 0);
        final more = s.transactions.fillUnread(t.id, out: _out, name: name, cats: _out ? cats : const [], learn: _learn);
        if (note.isNotEmpty || tags.isNotEmpty) s.transactions.saveDetails(t.id, note: note, tags: tags);
        final also = more == 0 ? '' : ', with $more more like it';
        widget.done(
          _out ? '$amt to $name filed as ${catNames(cats)}$also' : '$amt from $name saved$also',
          _Outcome.filled,
          undo,
        );
      case EntryMode.dup:
        final f = _first;
        if (_dup == _Dup.merged && f != null) {
          s.transactions.mergeDup(t!.id);
          s.transactions.fileAll(f.id, cats, note: note, tags: tags);
          widget.done('${f.name} filed · counted once', _Outcome.merged, undo);
        } else {
          s.transactions.keepBoth(t!.id);
          if (f != null) s.transactions.fileAll(f.id, cats, note: note, tags: tags);
          s.transactions.fileAll(t.id, cats, note: note, tags: tags);
          widget.done('Both ${t.name} payments filed', _Outcome.keptBoth, undo);
        }
      case EntryMode.credit:
        if (t!.manual) {
          _rename(s);
          s.transactions.setPaidWith(t.id, cash: _cash, account: _account);
        }
        final mt = _match;
        final String msg;
        if (_money == 'refund' && mt != null) {
          s.transactions.linkRefund(t.id, mt.id);
          msg = 'Linked · ${mt.cat?.full ?? 'your spend'} is ${rupees(t.paise, dec: false)} lower';
        } else if (_money == 'ignore') {
          s.transactions.ignore(t.id);
          msg = 'Left out of totals';
        } else {
          final income = _money == 'income';
          s.transactions.explainCredit(t.id, income ? 'income' : 'moneyBack');
          msg = income ? 'Saved as income' : 'Saved as money back';
        }
        if (note.isNotEmpty || tags.isNotEmpty) s.transactions.saveDetails(t.id, note: note, tags: tags);
        widget.done(msg, _Outcome.filed, undo);
      case EntryMode.queue:
        break;
    }
  }

  void _notExpense() {
    final s = context.ledger, t = this.t!, f = _first, undo = _undoPoint(s);
    _rename(s);
    if (m == EntryMode.dup) {
      if (_dup == _Dup.kept || f == null) {
        s.transactions.keepBoth(t.id);
        s.transactions.ignore(t.id);
      } else {
        s.transactions.mergeDup(t.id);
      }
      if (f != null) s.transactions.ignore(f.id);
    } else {
      s.transactions.ignore(t.id);
    }
    widget.done('$_payee marked not an expense', _Outcome.notExpense, undo);
  }

  Future<void> _delete() async {
    final t = this.t!;
    final sure = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(t.manual ? 'Delete this payment?' : 'Delete this SMS payment?', style: T.h),
        content: Text(
          t.manual
              ? 'It leaves every total. Undo brings it back.'
              : 'It leaves every total and its raw SMS is deleted. To keep it but not count it, use Not an expense.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            style: TextButton.styleFrom(foregroundColor: context.hc.up),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final s = context.ledger, undo = _undoPoint(s);
    s.transactions.deleteTxn(t.id);
    widget.done(t.status == TxnStatus.unread ? 'SMS deleted' : '${t.name} deleted', _Outcome.deleted, undo);
  }

  void _resolve(_Dup r) {
    setState(() => _dup = r);
    if (q && _sel.isNotEmpty) _save();
  }

  Future<void> _addTag() async {
    final tag = await askTag(context);
    if (tag != null) setState(() => _tags.add(tag));
  }

  Future<void> _pickWhen() async {
    final now = context.ledger.now();
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: now,
      initialDate: _day,
      helpText: 'When was it?',
    );
    if (d == null || !mounted) return;
    setState(() => _day = d);
    final v = await showTimePicker(context: context, initialTime: _time);
    if (v != null && mounted) setState(() => _time = v);
  }

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, queue = widget.queue, t = this.t;
    final title = q
        ? 'Review'
        : switch (m) {
            EntryMode.capture || EntryMode.dup => 'Add details',
            EntryMode.edit => t!.inflow ? 'Edit money in' : 'Edit expense',
            EntryMode.manual => _income ? 'Add income' : 'Add expense',
            EntryMode.gaps => 'Fill in the gaps',
            EntryMode.credit => 'Money in',
            EntryMode.queue => 'Review',
          };
    final missing = _missing;
    final save = switch (m) {
      EntryMode.credit => switch (_money) {
        'refund' => 'Link',
        'ignore' => 'Leave out',
        _ => 'Save',
      },
      EntryMode.manual when missing == null =>
        'Save ${rupees(amountPaise(_typed), dec: amountPaise(_typed) % 100 != 0)}',
      _ => 'Save',
    };

    return Scaffold(
      backgroundColor: hc.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NavBar(
              title: title,
              center: true,
              leading: IBtn(
                icon: Icons.close_rounded,
                tooltip: m == EntryMode.manual || m == EntryMode.edit
                    ? 'Close without saving'
                    : 'Close, keep for later',
                onPressed: () => Navigator.pop(context),
              ),
              actions: [
                if (queue != null) ...[
                  Text('${queue.pos} of ${queue.n}', style: T.s.merge(T.num).copyWith(color: hc.muted)),
                  BarAction('Skip', onPressed: queue.skip),
                ] else
                  Semantics(
                    label: missing,
                    child: BarAction(save, onPressed: missing == null ? _save : null),
                  ),
              ],
            ),
            if (queue != null)
              TweenAnimationBuilder<double>(
                tween: Tween(end: (queue.pos - 1) / queue.n),
                duration: const Duration(milliseconds: 250),
                builder: (_, v, _) => LinearProgressIndicator(value: v, semanticsLabel: 'Review progress'),
              ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(24, 8, 24, 32 + MediaQuery.paddingOf(context).bottom),
                children: [
                  for (final w in [
                    ?_attention(context),
                    ..._facts(context),
                    ..._details(context),
                    ?_sms(context),
                    ..._footer(context, missing),
                  ])
                    Padding(padding: const EdgeInsets.only(bottom: 20), child: w),
                ],
              ),
            ),
            if (queue?.snack case final msg?)
              Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.paddingOf(context).bottom),
                child: SnackPill(msg, onUndo: queue!.undo),
              ),
          ],
        ),
      ),
    );
  }

  // Slot: attention.
  Widget? _attention(BuildContext context) {
    final t = this.t;
    switch (m) {
      case EntryMode.gaps:
        return const HBanner(
          tone: BannerTone.err,
          icon: Icons.help_outline_rounded,
          title: 'Payee and direction not found',
          text: 'Say which way the money went and who it was.',
        );
      case EntryMode.credit when _match != null:
        final mt = _match;
        return HBanner(
          tone: BannerTone.ok,
          icon: Icons.undo_rounded,
          title: 'Looks like a refund',
          text: 'Same payee and amount as your ${mt.name} spend on ${dowDayMon(mt.when)}.',
        );
      case EntryMode.dup:
        final undo = [('Undo', () => setState(() => _dup = null))];
        if (_dup == _Dup.merged) {
          return HBanner(tone: BannerTone.ok, icon: Icons.check_rounded, title: 'Merged · counted once', actions: undo);
        }
        if (_dup == _Dup.kept) {
          return HBanner(tone: BannerTone.info, icon: Icons.check_rounded, title: 'Kept both payments', actions: undo);
        }
        final f = _first;
        final mins = f == null ? 0 : t!.when.difference(f.when).inMinutes.abs();
        final sameRef = f != null && f.ref.isNotEmpty && f.ref == t!.ref;
        return HBanner(
          tone: BannerTone.warn,
          icon: Icons.content_copy_rounded,
          title: 'Same payment, reported twice?',
          text:
              '${t!.sender} sent the same amount${sameRef ? ' and UPI Ref' : ''} '
              '${mins == 0 ? 'in the same minute' : '$mins minute${mins == 1 ? '' : 's'} later'}.',
          actions: [('Keep both', () => _resolve(_Dup.kept)), ('Merge into one', () => _resolve(_Dup.merged))],
        );
      default:
        return null;
    }
  }

  /// Typed in: cash, or which account (a UPI payment the bank sent no SMS for).
  Widget _paidWith(BuildContext context) {
    final accounts = context.ledger.accounts.all;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        FieldLabel(_income || (t?.inflow ?? false) ? 'Received in' : 'Paid from'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in accounts)
              HChip(
                a.label,
                kind: !_cash && _account == a.id ? ChipKind.sel : ChipKind.plain,
                onTap: () => setState(() {
                  _cash = false;
                  _account = a.id;
                }),
              ),
            HChip('Cash', kind: _cash ? ChipKind.sel : ChipKind.plain, onTap: () => setState(() => _cash = true)),
            HChip(
              accounts.isEmpty ? 'Bank account' : 'Another account',
              kind: !_cash && _account == null ? ChipKind.sel : ChipKind.plain,
              onTap: () => setState(() {
                _cash = false;
                _account = null;
              }),
            ),
          ],
        ),
      ],
    );
  }

  // Slot: the amount, and the facts that aren't on an SMS.
  List<Widget> _facts(BuildContext context) {
    final hc = context.hc, t = this.t;
    if (m == EntryMode.manual) {
      final now = context.ledger.now();
      return [
        Seg<bool>(
          label: 'Money in or out',
          value: _income,
          options: const [(false, '↑ Out', null), (true, '↓ In', null)],
          onChanged: (v) => setState(() {
            _income = v;
            _sel.clear();
            _kind = null;
          }),
        ),
        _AmountField(onChanged: (v) => setState(() => _typed = v), income: _income),
        Center(
          child: FChip(
            '${dayLabel(_day, now).split(' · ').first} · ${time12(DateTime(2026, 1, 1, _time.hour, _time.minute))}',
            leading: Icons.calendar_today_outlined,
            onTap: _pickWhen,
          ),
        ),
        _paidWith(context),
        InkField(
          label: _income ? 'Received from' : 'Paid to',
          hint: _income ? 'Optional · e.g. Acme Ltd' : 'Optional · e.g. vada pav stall',
          onChanged: (v) => _name = v,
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
        _paidWith(context),
        InkField(
          label: t.inflow ? 'Received from' : 'Paid to',
          initial: t.name,
          onChanged: (v) => setState(() => _name = v),
        ),
      ];
    }
    return [
      amount,
      if (m == EntryMode.gaps)
        Seg<bool>(
          label: 'Direction',
          value: _out,
          options: const [(true, '↑ Paid out', null), (false, '↓ Received', null)],
          onChanged: (v) => setState(() => _out = v),
        ),
      if (m != EntryMode.dup)
        InkField(
          label: m == EntryMode.gaps ? (_out ? 'Paid to' : 'Received from') : (t.inflow ? 'From' : 'Paid to'),
          hint: m == EntryMode.gaps ? 'Who was it?' : t.name,
          initial: m == EntryMode.gaps ? _name : t.name,
          onChanged: (v) => setState(() => _name = v),
        ),
    ];
  }

  // Slot: what it means to you.
  List<Widget> _details(BuildContext context) {
    final hc = context.hc, s = context.ledger, t = this.t;
    final hint = q
        ? (_ready ? 'tap to file & next' : '')
        : switch (m) {
            EntryMode.capture => _sel.isEmpty ? 'pick one or more' : '',
            EntryMode.credit => 'pick one',
            _ => '',
          };
    final noPicker = m == EntryMode.credit || (m == EntryMode.gaps && !_out) || (m == EntryMode.manual && _income);
    final sugg = {for (final g in (m == EntryMode.dup ? (_first ?? t!).sugg : t?.sugg ?? const <Sugg>[])) g.cat: g.why};
    // Suggested first, then the rest in your order.
    final order = [...sugg.keys, ...cats.where((c) => !sugg.containsKey(c))];
    final remember =
        (m == EntryMode.capture && t!.newPayee || m == EntryMode.edit) &&
        t!.merchantId != null &&
        _sel.length <= 1 &&
        !t.inflow;
    final bank = t?.acct.split(' ').first ?? '';
    final paise = m == EntryMode.manual ? amountPaise(_typed) : (t?.paise ?? 0);

    return [
      if (m == EntryMode.credit) _moneyChoices(context),
      if (m == EntryMode.manual && _income)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            const FieldLabel('What is it'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, _) in _incomeKinds)
                  HChip(
                    label,
                    kind: _kind == label ? ChipKind.sel : ChipKind.plain,
                    onTap: () => setState(() => _kind = label),
                  ),
              ],
            ),
          ],
        ),
      if (!noPicker && !(m == EntryMode.edit && t!.inflow))
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            FieldLabel('Category', trailing: hint.isEmpty ? null : hint),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in order)
                  HChip(
                    c.short,
                    cat: c,
                    why: sugg[c],
                    kind: _sel.contains(c) ? ChipKind.sel : (sugg.containsKey(c) ? ChipKind.sugg : ChipKind.plain),
                    onTap: () => _pick(c),
                  ),
                HChip('New', kind: ChipKind.add, icon: Icons.add_rounded, onTap: () => editCategory(context, null)),
              ],
            ),
            if (_sel.length > 1 && paise > 0)
              Text('${rupees(paise)} counts in full under each.', style: T.s.copyWith(color: hc.muted)),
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
              for (final tag in {..._tags, ...s.transactions.tagsInUse})
                HChip(
                  '# $tag',
                  kind: _tags.contains(tag) ? ChipKind.tagSel : ChipKind.tag,
                  onTap: () => setState(() => _tags.remove(tag) || _tags.add(tag)),
                ),
              HChip('New tag', kind: ChipKind.add, icon: Icons.add_rounded, onTap: _addTag),
            ],
          ),
        ],
      ),
      InkField(label: 'Note', hint: 'Add a note (optional)', initial: _note, onChanged: (v) => _note = v),
      if (remember || m == EntryMode.edit && !t!.inflow || m == EntryMode.gaps)
        HCard(
          child: Column(
            children: [
              if (remember)
                SwitchRow(
                  title: 'Remember for $_payee',
                  sub: _sel.isEmpty
                      ? 'Your pick becomes the 1-tap choice'
                      : (_remember ? 'Next time ${_sel.single.full} is 1 tap' : 'Ask again next time'),
                  value: _remember,
                  onChanged: (v) => setState(() => _remember = v),
                ),
              if (remember && m == EntryMode.edit) const LiDivider(),
              if (m == EntryMode.edit && !t!.inflow)
                SwitchRow(
                  title: 'Reimbursable',
                  sub: _reimb ? 'Kept out of spend until paid back' : 'Keep out of my spend until paid back',
                  value: _reimb,
                  onChanged: (v) => setState(() => _reimb = v),
                ),
              if (m == EntryMode.gaps)
                SwitchRow(
                  title: 'Learn this message format',
                  sub: _learn
                      ? 'Read${bank.isEmpty ? '' : ' $bank'} SMS like this by itself'
                      : 'Ask me again next time',
                  value: _learn,
                  onChanged: (v) => setState(() => _learn = v),
                ),
            ],
          ),
        ),
    ];
  }

  // Slot: what the SMS said.
  Widget? _sms(BuildContext context) {
    final t = _first ?? this.t;
    if (t == null || t.manual) return null;
    final dup = m == EntryMode.dup ? this.t! : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        const FieldLabel('Read from SMS'),
        Receipt(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              ReceiptHead(
                '${t.sender} · ${dayMon(t.when)}, ${time12(t.when)}',
                trailing: Text(
                  t.status == TxnStatus.unread ? 'unclear' : 'auto-filled',
                  style: T.s.copyWith(color: context.hc.muted),
                ),
              ),
              RawSms(t.raw),
              Divider(color: context.hc.line),
              Facts([
                (
                  'Amount',
                  '${rupees(t.paise)} · ${t.status == TxnStatus.unread ? 'unclear' : (t.inflow ? 'credit' : 'debit')}',
                ),
                if (t.acct.isNotEmpty) ('Account', t.acct),
                if (t.vpa.isNotEmpty) (t.inflow ? 'From' : 'Paid to', t.vpa),
                if (t.ref.isNotEmpty) ('UPI Ref', t.ref),
              ]),
              if (dup != null)
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Text(
                        '2nd SMS · ${dup.sender} · ${time12(dup.when)}',
                        style: T.s.copyWith(color: context.hc.muted),
                      ),
                    ),
                    switch (_dup) {
                      null => const HBadge('Duplicate?', tone: Tone.dup),
                      _Dup.merged => const HBadge('Merged'),
                      _Dup.kept => const HBadge('Kept'),
                    },
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  // Slot: the quiet actions at the end.
  List<Widget> _footer(BuildContext context, String? missing) {
    final hc = context.hc, t = this.t;
    Widget link(String label, VoidCallback onTap, {Color? color}) => Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: color ?? hc.muted,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w500),
        ),
        child: Text(label),
      ),
    );
    return [
      // In the queue there's no Save in the bar: a category tap files and moves on.
      if (q && !_ready)
        SizedBox(
          width: double.infinity,
          child: FilledButton(onPressed: missing == null ? _save : null, child: Text(missing ?? 'Save & next')),
        ),
      if (t != null && m != EntryMode.manual)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if ((m == EntryMode.capture || m == EntryMode.edit || m == EntryMode.dup) &&
                t.status != TxnStatus.ignored &&
                !t.inflow)
              link('Not an expense', _notExpense),
            link(t.status == TxnStatus.unread ? 'Delete this SMS' : 'Delete this payment', _delete, color: hc.up),
          ],
        ),
    ];
  }

  /// Money in: what is this money?
  Widget _moneyChoices(BuildContext context) {
    final t = this.t!, mt = _match;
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
        HCard(
          child: Column(
            children: [
              for (final (i, (k, l1, l2)) in options.indexed) ...[
                if (i > 0) const LiDivider(),
                Semantics(
                  inMutuallyExclusiveGroup: true,
                  checked: _money == k,
                  child: Li(
                    title: l1,
                    sub: l2,
                    onTap: () => setState(() => _money = k),
                    trailing: SizedBox(
                      width: 22,
                      child: _money == k ? Icon(Icons.check_rounded, color: context.hc.accent) : null,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The big amount, typed on the number keyboard (see [amountOk]); green for
/// money in.
class _AmountField extends StatelessWidget {
  const _AmountField({required this.onChanged, required this.income});
  final ValueChanged<String> onChanged;
  final bool income;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final style = T.num.copyWith(fontSize: 52, height: 60 / 52, fontWeight: FontWeight.w400, letterSpacing: -1.6);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: 4,
      children: [
        Text(currency.symbol.trim(), style: TextStyle(fontSize: 28, color: hc.faint)),
        IntrinsicWidth(
          child: Semantics(
            label: 'Amount',
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 40, maxWidth: 260),
              child: TextField(
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.center,
                inputFormatters: [TextInputFormatter.withFunction((old, v) => amountOk(v.text) ? v : old)],
                onChanged: onChanged,
                cursorColor: hc.accent,
                style: style.copyWith(color: income ? hc.down : hc.ink),
                decoration: InputDecoration.collapsed(
                  hintText: '0',
                  hintStyle: style.copyWith(color: hc.faint),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
