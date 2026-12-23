// The base of every cubit whose state comes from the ledger.
import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

/// A cubit that reads the ledger and reloads whenever it changes: a payment
/// is filed, a category renamed, an SMS captured. A subclass's state is a
/// function of the ledger and whatever the user has chosen on the page;
/// [reload] computes it again. The first state is computed the same way, in
/// the `super(...)` call, so a page never shows an empty first frame.
abstract class LedgerCubit<S> extends Cubit<S> {
  LedgerCubit(super.initialState, Stream<void> changes) {
    _changes = changes.listen((_) => reload());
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
