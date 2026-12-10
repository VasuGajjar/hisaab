// LedgerCubit: loads on creation, reloads on every ledger change, stops on close.
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/config/dependencies.dart';
import 'package:tracker/data/models/category.dart';
import 'package:tracker/utils/ledger_cubit.dart';

class _Count extends LedgerCubit<int> {
  _Count(this._ledger) : super(_ledger.transactions.between(DateTime(2000), DateTime(2100)).length, _ledger.database.changes);
  final Ledger _ledger;

  @override
  void reload() => emit(_ledger.transactions.between(DateTime(2000), DateTime(2100)).length);
}

void main() {
  test('reads the ledger at once and again after each change', () async {
    final l = Ledger.memory();
    final c = _Count(l);
    expect(c.state, 0);
    l.transactions.addManual(paise: 100, cats: [food], at: DateTime(2026));
    expect(c.state, 1);
    await c.close();
    l.transactions.addManual(paise: 200, cats: [food], at: DateTime(2026));
    expect(c.state, 1);
    l.dispose();
  });
}
