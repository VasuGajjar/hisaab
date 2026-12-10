// Remembered payees: the payees that file themselves.
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/repositories/category_repository.dart';
import 'package:tracker/data/repositories/settings_repository.dart';
import 'package:tracker/utils/ledger_cubit.dart';

class RulesState {
  const RulesState(this.rules, {required this.autoFile});
  final List<Rule> rules;

  /// Payments to these payees file with no tap.
  final bool autoFile;
}

class RulesCubit extends LedgerCubit<RulesState> {
  RulesCubit(this._categories, this._settings) : super(_read(_categories, _settings), _categories.changes);

  final CategoryRepository _categories;
  final SettingsRepository _settings;

  static RulesState _read(CategoryRepository c, SettingsRepository s) => RulesState(c.rulesList, autoFile: s.autoFile);

  @override
  void reload() => emit(_read(_categories, _settings));

  /// null forgets the rule: the next payment asks again.
  void setRule(int merchantId, Cat? cat) => _categories.setRule(merchantId, cat);
}
