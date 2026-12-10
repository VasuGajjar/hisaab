// Sheets that pick or edit what a payment is filed under: the category
// editor, the category picker, and the currency picker.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/data/models/category.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/chips.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/money.dart';
import 'package:tracker/ui/core/ui/sheet.dart';
import 'package:tracker/ui/core/ui/snack.dart';
import 'package:tracker/ui/settings/view_models/categories_cubit.dart';
import 'package:tracker/utils/format.dart';

/// Every currency in a sheet; the one picked is what amounts are shown in.
Future<void> pickCurrency(BuildContext context, void Function(Currency) onPick) => showHSheet<void>(
  context,
  (c) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          const Text('Currency', style: T.h),
          Text("Changes how amounts are shown. They aren't converted.", style: T.s.copyWith(color: c.hc.muted)),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final (i, cur) in currencies.indexed)
                  Opt(
                    cur.name,
                    count: cur.tag,
                    on: cur == currency,
                    radio: true,
                    last: i == currencies.length - 1,
                    onTap: () {
                      onPick(cur);
                      Navigator.pop(c);
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  ),
);

/// All categories in a sheet; pops with the picked one. For a payee rule,
/// which is one category.
Future<Cat?> pickCategory(BuildContext context, {Cat? selected}) => showHSheet<Cat>(
  context,
  (c) => BlocProvider(
    create: (c) => CategoriesCubit(c.read()),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: BlocBuilder<CategoriesCubit, CategoriesState>(
          builder: (c, state) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              const Text('Category', style: T.h),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final cat in state.cats)
                    HChip(
                      cat.short,
                      cat: cat,
                      kind: cat == selected ? ChipKind.sel : ChipKind.plain,
                      onTap: () => Navigator.pop(c, cat),
                    ),
                  HChip('New', kind: ChipKind.add, icon: Icons.add_rounded, onTap: () => editCategory(c, null)),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);

/// Adds a category ([c] null) or edits one: name and colour.
Future<void> editCategory(BuildContext context, Cat? c) => showHSheet<void>(
  context,
  (_) => BlocProvider(create: (b) => CategoryEditorCubit(b.read(), c), child: CategoryEditor(c)),
);

class CategoryEditor extends StatefulWidget {
  const CategoryEditor(this.cat, {super.key});
  final Cat? cat;

  @override
  State<CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<CategoryEditor> {
  late final _name = TextEditingController(text: widget.cat?.full);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Asks where its payments go, then deletes the category.
  Future<void> _delete() async {
    final cubit = context.read<CategoryEditorCubit>(), c = widget.cat!, use = cubit.usage;
    final used = use.payments + use.rules > 0;
    var to = catOf('other')!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text('Delete ${c.full}?', style: T.h),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text(
                used
                    ? '${plural(use.payments, 'payment')}${use.rules > 0 ? ' and ${plural(use.rules, 'payee rule')}' : ''} move to:'
                    : 'Nothing is filed under it.',
              ),
              if (used)
                DropdownButton<Cat>(
                  value: to,
                  isExpanded: true,
                  items: [
                    for (final x in cats)
                      if (x != c) DropdownMenuItem(value: x, child: Text(x.full)),
                  ],
                  onChanged: (v) => set(() => to = v!),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
            TextButton(
              onPressed: () => Navigator.pop(d, true),
              style: TextButton.styleFrom(foregroundColor: d.hc.up),
              child: const Text('Delete'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    cubit.delete(to);
    toast(context, used ? '${c.full} deleted · moved to ${to.full}' : '${c.full} deleted');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, cubit = context.read<CategoryEditorCubit>();
    Widget pick(bool on, String label, Widget child, VoidCallback onTap) => Semantics(
      button: true,
      selected: on,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: on ? hc.ink : Colors.transparent, width: 2),
          ),
          child: child,
        ),
      ),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Text(widget.cat == null ? 'New category' : 'Edit category', style: T.h),
              TextField(
                controller: _name,
                autofocus: widget.cat == null,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Name', hintText: 'e.g. Pets'),
              ),
              const Eyebrow('Colour'),
              BlocBuilder<CategoryEditorCubit, CategoryEditorState>(
                builder: (context, state) => Wrap(
                  spacing: 2,
                  runSpacing: 2,
                  children: [
                    for (final b in builtInCats)
                      pick(
                        b == state.style,
                        '${b.full} colour',
                        Dot(b.of(context), size: 24),
                        () => cubit.pickStyle(b),
                      ),
                  ],
                ),
              ),
              Row(
                spacing: 8,
                children: [
                  if (widget.cat != null && widget.cat!.key != 'other')
                    TextButton(
                      onPressed: _delete,
                      style: TextButton.styleFrom(foregroundColor: hc.up),
                      child: const Text('Delete'),
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(foregroundColor: hc.muted),
                    child: const Text('Cancel'),
                  ),
                  ListenableBuilder(
                    listenable: _name,
                    builder: (_, _) => FilledButton(
                      onPressed: _name.text.trim().isEmpty
                          ? null
                          : () {
                              cubit.save(_name.text);
                              Navigator.pop(context);
                            },
                      child: const Text('Save'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
