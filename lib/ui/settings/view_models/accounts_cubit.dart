// Accounts: yours, and the payees that are you.
import 'package:tracker/data/models/account.dart';
import 'package:tracker/data/repositories/account_repository.dart';
import 'package:tracker/utils/ledger_cubit.dart';

class AccountsState {
  const AccountsState({required this.accounts, required this.mine, required this.others});
  final List<Account> accounts;

  /// Payees marked as you, and the rest, to pick from.
  final List<Payee> mine, others;
}

class AccountsCubit extends LedgerCubit<AccountsState> {
  AccountsCubit(this._accounts) : super(_read(_accounts), _accounts.changes);

  final AccountRepository _accounts;

  static AccountsState _read(AccountRepository a) =>
      AccountsState(accounts: a.all, mine: a.payees(own: true), others: a.payees(own: false));

  @override
  void reload() => emit(_read(_accounts));

  /// One with no bank SMS here (another bank, a wallet).
  void addAccount(String bank, String last4, String alias) => _accounts.addAccount(bank, last4, alias);

  /// Names an account ('' clears it), to tell two at one bank apart.
  void setAlias(int id, String alias) => _accounts.setAlias(id, alias);

  void setOwnPayee(int id, bool own) => _accounts.setOwnPayee(id, own);
}
