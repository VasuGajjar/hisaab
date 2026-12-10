// Banks & SMS formats: which banks are read, and the formats learned.
import 'package:tracker/data/models/account.dart';
import 'package:tracker/data/repositories/account_repository.dart';
import 'package:tracker/utils/ledger_cubit.dart';

class BanksState {
  const BanksState(this.banks, this.formats);
  final List<BankEntry> banks;
  final List<LearnedFormat> formats;
}

class BanksCubit extends LedgerCubit<BanksState> {
  BanksCubit(this._accounts) : super(_read(_accounts), _accounts.changes);

  final AccountRepository _accounts;

  static BanksState _read(AccountRepository a) => BanksState(a.bankList, a.learnedFormats);

  @override
  void reload() => emit(_read(_accounts));

  void setBankOn(String name, bool on) => _accounts.setBankOn(name, on);
  void removeBank(String name) => _accounts.removeBank(name);
  void forgetFormat(String shape) => _accounts.forgetFormat(shape);

  /// Reads SMS naming [name] (or the [words] it's known by) from now on.
  void addBank(String name, String words) => _accounts.addBank(name, words);
}
