// Categories: the list in your order, and the editor for one.
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/repositories/category_repository.dart';
import 'package:tracker/utils/ledger_cubit.dart';

class CategoriesState {
  const CategoriesState(this.cats, this.payments);
  final List<Cat> cats;

  /// How many payments each category holds, by key.
  final Map<String, int> payments;
}

class CategoriesCubit extends LedgerCubit<CategoriesState> {
  CategoriesCubit(this._categories) : super(_read(_categories), _categories.changes);

  final CategoryRepository _categories;

  static CategoriesState _read(CategoryRepository c) =>
      CategoriesState([...cats], {for (final x in cats) x.key: c.catUsage(x).payments});

  @override
  void reload() => emit(_read(_categories));

  void move(Cat c, int index) => _categories.moveCat(c, index);
}

class CategoryEditorState {
  const CategoryEditorState(this.style);

  /// The built-in category whose colour it uses.
  final Cat style;
}

/// Adds a category ([cat] null) or edits one: its colour, and deleting it.
/// A ledger change leaves the colour you picked alone, so no [LedgerCubit].
class CategoryEditorCubit extends Cubit<CategoryEditorState> {
  CategoryEditorCubit(this._categories, this.cat) : super(CategoryEditorState(_styleOf(_categories, cat)));

  final CategoryRepository _categories;
  final Cat? cat;

  static Cat _styleOf(CategoryRepository c, Cat? cat) {
    final key = cat == null ? 'other' : c.catStyle(cat);
    return builtInCats.firstWhere((x) => x.key == key, orElse: () => other);
  }

  void pickStyle(Cat style) => emit(CategoryEditorState(style));

  void save(String name) => _categories.saveCat(key: cat?.key, name: name, style: state.style);

  /// What is filed under the category being edited.
  CatUsage get usage => _categories.catUsage(cat!);

  /// Where its payments can go once it's deleted, and the one offered first.
  List<Cat> get targets => [
    for (final x in cats)
      if (x != cat) x,
  ];
  Cat get defaultTarget => catOf('other')!;

  void delete(Cat to) => _categories.deleteCat(cat!, to);
}
