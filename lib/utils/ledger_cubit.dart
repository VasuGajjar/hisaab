// The base of every cubit whose state comes from the ledger.
import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

/// A cubit that reads the ledger and reloads whenever it changes: a payment
/// is filed, a category renamed, an SMS captured. Subclasses fill [reload];
/// it runs once on creation, so a page never shows an empty first frame.
///
/// [reload] runs from this constructor, so it may only use what the subclass
/// sets in its initializer list (constructor parameters), never `late` fields.
abstract class LedgerCubit<S> extends Cubit<S> {
  LedgerCubit(super.initialState, Stream<void> changes) {
    _changes = changes.listen((_) => reload());
    reload();
  }

  late final StreamSubscription<void> _changes;

  /// Recomputes the state from the ledger, keeping what the user has chosen.
  void reload();

  @override
  Future<void> close() {
    _changes.cancel();
    return super.close();
  }
}
