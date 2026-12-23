// The Entry page: one item in one mode. A mode only changes what goes in each
// slot of the page, never their order:
// bar · attention · amount · facts · your details · what the SMS said.
import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:tracker/data/models/account.dart';
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/data/repositories/account_repository.dart';
import 'package:tracker/data/repositories/category_repository.dart';
import 'package:tracker/data/repositories/transaction_repository.dart';
import 'package:tracker/utils/format.dart';
import 'package:tracker/utils/ledger_cubit.dart';

/// What the page is for: a spend waiting for a category, an edit, a new
/// payment typed in, an unreadable SMS to fill in, a possible duplicate, or
/// money in to explain.
enum EntryMode { capture, edit, manual, gaps, dup, credit }

enum EntryOutcome { filed, merged, keptBoth, filled, deleted, notExpense, skipped }

/// A possible duplicate, settled: one payment, or two.
enum DupChoice { merged, kept }

/// What a finished item tells its page: a message to show, what happened,
/// and how to take it back.
class EntryResult {
  const EntryResult(this.msg, this.outcome, this.undo);
  final String msg;
  final EntryOutcome outcome;
  final VoidCallback undo;
}

/// What money in can be, typed in: (label, stored kind).
const incomeKinds = [
  ('Salary', 'income'),
  ('Refund', 'refund'),
  ('Money back', 'moneyBack'),
  ('Interest', 'income'),
  ('Other', 'income'),
];

/// "Food & dining", or "Food + Groceries" for several.
String catNames(Iterable<Cat> cs) => cs.length == 1 ? cs.single.full : cs.map((c) => c.short).join(' + ');

/// "Swiggy filed as Food & dining", plus the payee's other pending payments
/// that remembering filed with it.
String filedMsg(String name, Iterable<Cat> cs, int more) =>
    '$name filed as ${catNames(cs)}${more == 0 ? '' : ', with $more more from them'}';

const _unset = Object();

class EntryState {
  const EntryState({
    required this.mode,
    required this.t,
    required this.inQueue,
    required this.first,
    required this.match,
    required this.now,
    required this.accounts,
    required this.tagsInUse,
    required this.time,
    required this.day,
    required this.money,
    this.selected = const {},
    this.name = '',
    this.note = '',
    this.tags = const {},
    this.reimb = false,
    this.remember = true,
    this.learn = true,
    this.out = true,
    this.dup,
    this.income = false,
    this.kind,
    this.cash = true,
    this.account,
    this.typed = '',
  });

  final EntryMode mode;

  /// The payment; null for a new one.
  final Txn? t;

  /// One of the queue's items: a category tap files it and moves on.
  final bool inQueue;

  /// Dup mode: the first SMS, which stays the source.
  final Txn? first;

  /// Credit mode: the spend it refunds, linked already or likely.
  final Txn? match;
  final DateTime now;

  /// Your accounts and the tags in use, to pick from.
  final List<Account> accounts;
  final List<String> tagsInUse;

  // What the user has chosen or typed.
  final Set<Cat> selected;

  /// The payee: as edited, or typed (fill the gaps, typed in).
  final String name, note;
  final Set<String> tags;
  final bool reimb, remember, learn, out;
  final DupChoice? dup;

  /// Typed in: money in, and what kind.
  final bool income;
  final String? kind;

  /// Typed in (added or edited): cash, else from [account]; null = not listed.
  final bool cash;
  final int? account;

  /// The amount as typed.
  final String typed;
  final TimeOfDay time;
  final DateTime day;

  /// Credit mode: refund, moneyBack, income or ignore.
  final String money;

  EntryState copyWith({
    List<Account>? accounts,
    List<String>? tagsInUse,
    Set<Cat>? selected,
    String? name,
    String? note,
    Set<String>? tags,
    bool? reimb,
    bool? remember,
    bool? learn,
    bool? out,
    Object? dup = _unset,
    bool? income,
    Object? kind = _unset,
    bool? cash,
    Object? account = _unset,
    String? typed,
    TimeOfDay? time,
    DateTime? day,
    String? money,
  }) => EntryState(
    mode: mode,
    t: t,
    inQueue: inQueue,
    first: first,
    match: match,
    now: now,
    accounts: accounts ?? this.accounts,
    tagsInUse: tagsInUse ?? this.tagsInUse,
    selected: selected ?? this.selected,
    name: name ?? this.name,
    note: note ?? this.note,
    tags: tags ?? this.tags,
    reimb: reimb ?? this.reimb,
    remember: remember ?? this.remember,
    learn: learn ?? this.learn,
    out: out ?? this.out,
    dup: identical(dup, _unset) ? this.dup : dup as DupChoice?,
    income: income ?? this.income,
    kind: identical(kind, _unset) ? this.kind : kind as String?,
    cash: cash ?? this.cash,
    account: identical(account, _unset) ? this.account : account as int?,
    typed: typed ?? this.typed,
    time: time ?? this.time,
    day: day ?? this.day,
    money: money ?? this.money,
  );

  /// The payee: as edited, else as read.
  String get payee => name.trim().isEmpty ? t!.name : name.trim();

  /// In the queue a category tap files the item when nothing else is missing.
  bool get ready => switch (mode) {
    EntryMode.capture => true,
    EntryMode.gaps => out && name.trim().isNotEmpty,
    EntryMode.dup => dup != null,
    _ => false,
  };

  /// Save's label when it can't save yet; null when it can.
  String? get missing => switch (mode) {
    EntryMode.manual =>
      amountPaise(typed) == 0
          ? 'Enter an amount'
          : income
          ? (kind == null ? 'Pick what it is' : null)
          : (selected.isEmpty ? 'Pick a category' : null),
    EntryMode.capture ||
    EntryMode.edit => selected.isEmpty && t!.status != TxnStatus.ignored ? 'Pick a category' : null,
    EntryMode.gaps =>
      name.trim().isEmpty
          ? 'Add who it was'
          : out && selected.isEmpty
          ? 'Pick a category'
          : null,
    EntryMode.dup => dup == null ? 'Merge or keep?' : (selected.isEmpty ? 'Pick a category' : null),
    EntryMode.credit => null,
  };

  String get title => inQueue
      ? 'Review'
      : switch (mode) {
          EntryMode.capture || EntryMode.dup => 'Add details',
          EntryMode.edit => t!.inflow ? 'Edit money in' : 'Edit expense',
          EntryMode.manual => income ? 'Add income' : 'Add expense',
          EntryMode.gaps => 'Fill in the gaps',
          EntryMode.credit => 'Money in',
        };

  String get saveLabel => switch (mode) {
    EntryMode.credit => switch (money) {
      'refund' => 'Link',
      'ignore' => 'Leave out',
      _ => 'Save',
    },
    EntryMode.manual when missing == null => 'Save ${amt(amountPaise(typed))}',
    _ => 'Save',
  };

  String get closeTooltip =>
      mode == EntryMode.manual || mode == EntryMode.edit ? 'Close without saving' : 'Close, keep for later';

  /// The amount: as typed, or the payment's own.
  int get paise => mode == EntryMode.manual ? amountPaise(typed) : (t?.paise ?? 0);

  /// The category picker is shown (money in has none).
  bool get picksCategory {
    final none = mode == EntryMode.credit || (mode == EntryMode.gaps && !out) || (mode == EntryMode.manual && income);
    return !none && !(mode == EntryMode.edit && t!.inflow);
  }

  /// What sits at the right of the Category label.
  String get categoryHint => inQueue
      ? (ready ? 'tap to file & next' : '')
      : switch (mode) {
          EntryMode.capture => selected.isEmpty ? 'pick one or more' : '',
          EntryMode.credit => 'pick one',
          _ => '',
        };

  /// Suggested categories and why.
  Map<Cat, String> get suggestions => {
    for (final g in (mode == EntryMode.dup ? (first ?? t!).sugg : t?.sugg ?? const <Sugg>[])) g.cat: g.why,
  };

  /// Suggested first, then the rest in your order.
  List<Cat> get categoryOrder => [...suggestions.keys, ...cats.where((c) => !suggestions.containsKey(c))];

  /// "Remember for this payee" is on offer.
  bool get canRemember =>
      (mode == EntryMode.capture && t!.newPayee || mode == EntryMode.edit) &&
      t!.merchantId != null &&
      selected.length <= 1 &&
      !t!.inflow;

  /// The bank the payment's account is at: its label's first word.
  String get bank => t?.acct.split(' ').first ?? '';

  /// The SMS shown under the form: the first of a duplicate pair, else the payment's own.
  Txn? get smsSource => first ?? t;
}

class EntryCubit extends LedgerCubit<EntryState> {
  EntryCubit(
    this._transactions,
    CategoryRepository categories,
    this._accounts, {
    required EntryMode mode,
    Txn? t,
    bool inQueue = false,
  }) : super(_initial(_transactions, categories, _accounts, mode, t, inQueue), _transactions.changes);

  final TransactionRepository _transactions;
  final AccountRepository _accounts;

  static EntryState _initial(
    TransactionRepository tx,
    CategoryRepository categories,
    AccountRepository accounts,
    EntryMode mode,
    Txn? t,
    bool inQueue,
  ) {
    final now = tx.now();
    final first = mode == EntryMode.dup && t!.dupOf != null ? tx.txn(t.dupOf!) : null;
    final match = mode != EntryMode.credit
        ? null
        : t!.refundOf != null
        ? tx.txn(t.refundOf!)
        : tx.refundMatch(t);
    return EntryState(
      mode: mode,
      t: t,
      inQueue: inQueue,
      first: first,
      match: match,
      now: now,
      accounts: accounts.all,
      tagsInUse: tx.tagsInUse,
      selected: switch (mode) {
        EntryMode.edit when t!.status == TxnStatus.filed =>
          t.splits.length > 1 ? {for (final (c, _) in t.splits) c} : {?t.cat},
        EntryMode.dup => {?catOf(categories.ruleOf(t!.id))},
        _ => <Cat>{},
      },
      name: t == null || t.status == TxnStatus.unread ? '' : t.name,
      note: t?.note ?? '',
      tags: {...?t?.tags},
      reimb: t?.reimb ?? false,
      cash: t?.source != 'other',
      account: t?.accountId,
      time: TimeOfDay.fromDateTime(now),
      day: dayStart(now),
      money: t?.creditKind ?? (match != null ? 'refund' : 'moneyBack'),
    );
  }

  /// What you've chosen stays; the lists to choose from are read again (a
  /// category or tag may have just been added).
  @override
  void reload() => emit(state.copyWith(accounts: _accounts.all, tagsInUse: _transactions.tagsInUse));

  // -------------------------------------------------------------------------
  // What the user chooses

  void setName(String v) => emit(state.copyWith(name: v));
  void setNote(String v) => emit(state.copyWith(note: v));
  void setTyped(String v) => emit(state.copyWith(typed: v));
  void setRemember(bool v) => emit(state.copyWith(remember: v));
  void setLearn(bool v) => emit(state.copyWith(learn: v));
  void setReimb(bool v) => emit(state.copyWith(reimb: v));
  void setOut(bool v) => emit(state.copyWith(out: v));
  void setMoney(String v) => emit(state.copyWith(money: v));
  void setKind(String label) => emit(state.copyWith(kind: label));

  /// Money in or out, typed in.
  void setIncome(bool v) => emit(state.copyWith(income: v, selected: {}, kind: null));

  /// Paid in cash, or from [account] (null = another account, not listed).
  void payWith({required bool cash, int? account}) =>
      emit(cash ? state.copyWith(cash: true) : state.copyWith(cash: false, account: account));

  /// Adds a tag, new or not.
  void addTag(String tag) => emit(state.copyWith(tags: {...state.tags, tag}));

  void toggleTag(String tag) =>
      emit(state.copyWith(tags: state.tags.contains(tag) ? ({...state.tags}..remove(tag)) : {...state.tags, tag}));

  void setWhen(DateTime day, [TimeOfDay? time]) => emit(state.copyWith(day: day, time: time));

  /// Takes back a duplicate decision.
  void undoDup() => emit(state.copyWith(dup: null));

  /// A category tap. In the queue it files the item when nothing else is
  /// missing: the result is then returned.
  EntryResult? pick(Cat c) {
    if (state.inQueue && state.ready) return save(only: {c});
    emit(
      state.copyWith(selected: state.selected.contains(c) ? ({...state.selected}..remove(c)) : {...state.selected, c}),
    );
    return null;
  }

  /// Merge or keep a possible duplicate. In the queue, with a category
  /// picked, that files it: the result is then returned.
  EntryResult? resolve(DupChoice r) {
    emit(state.copyWith(dup: r));
    return state.inQueue && state.selected.isNotEmpty ? save() : null;
  }

  // -------------------------------------------------------------------------
  // What it does to the ledger. Each returns what to tell the page.

  /// Undo for the payment and, in dup mode, the first SMS too.
  VoidCallback _undoPoint() {
    final a = _transactions.undoPoint(state.t!.id), f = state.first;
    final b = f == null ? null : _transactions.undoPoint(f.id);
    return () {
      a();
      b?.call();
    };
  }

  void _rename() {
    if (state.payee != state.t!.name) _transactions.rename(state.t!.id, state.payee);
  }

  /// Files, saves or applies the choices, as the mode says. [only]: just these categories.
  EntryResult save({Set<Cat>? only}) {
    final s = state, cats = (only ?? s.selected).toList(), note = s.note, tags = s.tags;
    final t = s.t;
    final undo = t == null ? () {} : _undoPoint();
    switch (s.mode) {
      case EntryMode.capture:
        _rename();
        final more = _transactions.fileAll(t!.id, cats, remember: s.remember, note: note, tags: tags);
        return EntryResult(filedMsg(s.payee, cats, more), EntryOutcome.filed, undo);
      case EntryMode.edit:
        _rename();
        if (t!.manual) _transactions.setPaidWith(t.id, cash: s.cash, account: s.account);
        final split = {for (final (c, _) in t.splits) c};
        if (cats.isEmpty || (split.length > 1 && split.length == cats.length && split.containsAll(cats))) {
          _transactions.saveDetails(t.id, note: note, tags: tags, reimb: s.reimb);
        } else {
          _transactions.fileAll(t.id, cats, remember: s.remember, note: note, tags: tags, reimb: s.reimb);
        }
        return EntryResult('Changes saved · ${s.payee}', EntryOutcome.filed, undo);
      case EntryMode.manual:
        final paise = amountPaise(s.typed);
        final income = s.income ? incomeKinds.firstWhere((k) => k.$1 == s.kind) : null;
        final id = _transactions.addManual(
          paise: paise,
          cats: income == null ? cats : const [],
          income: income == null ? null : (income.$2, income.$1),
          cash: s.cash,
          account: s.account,
          note: note,
          payee: s.name,
          at: DateTime(s.day.year, s.day.month, s.day.day, s.time.hour, s.time.minute),
        );
        if (tags.isNotEmpty) _transactions.saveDetails(id, tags: tags);
        return EntryResult(
          income != null
              ? '${amt(paise)} in added · ${income.$1}'
              : '${amt(paise)} ${s.cash ? 'cash' : 'spend'} added · ${catNames(cats)}',
          EntryOutcome.filed,
          undo,
        );
      case EntryMode.gaps:
        final name = s.name.trim(), shown = amt(t!.paise);
        final more = _transactions.fillUnread(
          t.id,
          out: s.out,
          name: name,
          cats: s.out ? cats : const [],
          learn: s.learn,
        );
        if (note.isNotEmpty || tags.isNotEmpty) _transactions.saveDetails(t.id, note: note, tags: tags);
        final also = more == 0 ? '' : ', with $more more like it';
        return EntryResult(
          s.out ? '$shown to $name filed as ${catNames(cats)}$also' : '$shown from $name saved$also',
          EntryOutcome.filled,
          undo,
        );
      case EntryMode.dup:
        final f = s.first;
        if (s.dup == DupChoice.merged && f != null) {
          _transactions.mergeDup(t!.id);
          _transactions.fileAll(f.id, cats, note: note, tags: tags);
          return EntryResult('${f.name} filed · counted once', EntryOutcome.merged, undo);
        }
        _transactions.keepBoth(t!.id);
        if (f != null) _transactions.fileAll(f.id, cats, note: note, tags: tags);
        _transactions.fileAll(t.id, cats, note: note, tags: tags);
        return EntryResult('Both ${t.name} payments filed', EntryOutcome.keptBoth, undo);
      case EntryMode.credit:
        if (t!.manual) {
          _rename();
          _transactions.setPaidWith(t.id, cash: s.cash, account: s.account);
        }
        final mt = s.match;
        final String msg;
        if (s.money == 'refund' && mt != null) {
          _transactions.linkRefund(t.id, mt.id);
          msg = 'Linked · ${mt.cat?.full ?? 'your spend'} is ${rupees(t.paise, dec: false)} lower';
        } else if (s.money == 'ignore') {
          _transactions.ignore(t.id);
          msg = 'Left out of totals';
        } else {
          final income = s.money == 'income';
          _transactions.explainCredit(t.id, income ? 'income' : 'moneyBack');
          msg = income ? 'Saved as income' : 'Saved as money back';
        }
        if (note.isNotEmpty || tags.isNotEmpty) _transactions.saveDetails(t.id, note: note, tags: tags);
        return EntryResult(msg, EntryOutcome.filed, undo);
    }
  }

  /// Keeps the payment but never counts it.
  EntryResult notExpense() {
    final s = state, t = s.t!, f = s.first, undo = _undoPoint();
    _rename();
    if (s.mode == EntryMode.dup) {
      if (s.dup == DupChoice.kept || f == null) {
        _transactions.keepBoth(t.id);
        _transactions.ignore(t.id);
      } else {
        _transactions.mergeDup(t.id);
      }
      if (f != null) _transactions.ignore(f.id);
    } else {
      _transactions.ignore(t.id);
    }
    return EntryResult('${s.payee} marked not an expense', EntryOutcome.notExpense, undo);
  }

  /// Deletes the payment and its raw SMS.
  EntryResult delete() {
    final t = state.t!, undo = _undoPoint();
    _transactions.deleteTxn(t.id);
    return EntryResult(t.status == TxnStatus.unread ? 'SMS deleted' : '${t.name} deleted', EntryOutcome.deleted, undo);
  }
}
