// Review: everything waiting on you, one at a time. It walks the items that
// were pending on opening; each one leaves with Undo.
import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/data/repositories/settings_repository.dart';
import 'package:tracker/data/repositories/transaction_repository.dart';
import 'package:tracker/ui/entry/view_models/entry_cubit.dart';
import 'package:tracker/utils/ledger_cubit.dart';

class ReviewState {
  const ReviewState({
    required this.ids,
    required this.done,
    required this.position,
    required this.current,
    required this.auto,
    required this.checkIn,
    this.snack,
  });

  /// The items pending on opening.
  final List<int> ids;

  /// What has been dealt with, in order, each with how to take it back.
  final List<(Txn, EntryOutcome, VoidCallback)> done;

  /// 1-based place of [current] among [ids].
  final int position;

  /// The next item; null once none is left.
  final Txn? current;

  /// Items filed along with an earlier one from the same payee.
  final List<Txn> auto;

  /// When the next daily check-in is, if there is one.
  final TimeOfDay? checkIn;

  /// The message under the page, with Undo, for the last item.
  final String? snack;

  int get n => ids.length;

  List<Txn> by(EntryOutcome o) => [
    for (final (t, x, _) in done)
      if (x == o) t,
  ];
}

class ReviewCubit extends LedgerCubit<ReviewState> {
  ReviewCubit(this._transactions, this._settings)
    : super(
        _read(_transactions, _settings, _transactions.queue().map((t) => t.id).toList(), const [], null),
        _transactions.changes,
      );

  final TransactionRepository _transactions;
  final SettingsRepository _settings;

  static ReviewState _read(
    TransactionRepository transactions,
    SettingsRepository settings,
    List<int> ids,
    List<(Txn, EntryOutcome, VoidCallback)> done,
    String? snack,
  ) {
    final pending = [for (final t in transactions.queue()) t.id];
    final seen = {for (final (t, _, _) in done) t.id};
    // Filing a payee with remember files their later items too: those count as done.
    final left = [
      for (final id in ids)
        if (!seen.contains(id) && pending.contains(id)) id,
    ];
    return ReviewState(
      ids: ids,
      done: done,
      position: ids.length - left.length + 1,
      current: left.isEmpty ? null : transactions.txn(left.first),
      auto: [
        for (final id in ids)
          if (!seen.contains(id) && !pending.contains(id)) ?transactions.txn(id),
      ],
      checkIn: settings.reminderOn ? settings.reminderAt : null,
      snack: snack,
    );
  }

  @override
  void reload() => emit(_read(_transactions, _settings, state.ids, state.done, state.snack));

  /// [q] is dealt with: [msg] shows under the page, with [undo].
  void move(Txn q, EntryOutcome o, String msg, VoidCallback undo) =>
      emit(_read(_transactions, _settings, state.ids, [...state.done, (q, o, undo)], msg));

  /// Keeps [q] for later.
  void skip(Txn q) => move(q, EntryOutcome.skipped, '${q.name} skipped · kept for later', () {});

  /// Takes the last item back.
  void undo() {
    if (state.done.isEmpty) return;
    final done = [...state.done];
    final (_, _, last) = done.removeLast();
    emit(_read(_transactions, _settings, state.ids, done, null));
    last();
  }
}
