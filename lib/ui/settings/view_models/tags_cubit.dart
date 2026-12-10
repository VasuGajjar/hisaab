// Tags: every tag and how many payments carry it.
import 'package:tracker/data/repositories/transaction_repository.dart';
import 'package:tracker/utils/ledger_cubit.dart';

class TagsState {
  const TagsState(this.tags);
  final List<(String, int)> tags;
}

class TagsCubit extends LedgerCubit<TagsState> {
  TagsCubit(this._transactions) : super(TagsState(_transactions.tagCounts), _transactions.changes);

  final TransactionRepository _transactions;

  @override
  void reload() => emit(TagsState(_transactions.tagCounts));

  /// Renames [tag] on every payment; into one a payment already has, the two merge.
  void rename(String tag, String to) => _transactions.renameTag(tag, to);

  /// Takes [tag] off every payment.
  void delete(String tag) => _transactions.deleteTag(tag);
}
