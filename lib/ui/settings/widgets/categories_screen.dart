// Categories: your list, in your order. Drag to reorder, tap to edit.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/money.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/settings/view_models/categories_cubit.dart';
import 'package:tracker/ui/settings/widgets/category_sheets.dart';
import 'package:tracker/utils/format.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, cubit = context.read<CategoriesCubit>();
    return BlocBuilder<CategoriesCubit, CategoriesState>(
      builder: (context, state) {
        final list = state.cats;
        BorderRadius corners(int i) => BorderRadius.vertical(
          top: Radius.circular(i == 0 ? 18 : 0),
          bottom: Radius.circular(i == list.length - 1 ? 18 : 0),
        );
        return LitePage(
          bar: NavBar(
            title: 'Categories',
            leading: const BackBtn(),
            actions: [BarAction('Add', onPressed: () => editCategory(context, null))],
          ),
          body: ReorderableListView.builder(
            header: const Note('Drag to reorder. The order sets the picker on the add screen.'),
            footer: const Note(
              'Deleting a category moves its payments to one you pick.',
              padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
              faint: true,
            ),
            buildDefaultDragHandles: false,
            padding: EdgeInsets.fromLTRB(24, 0, 24, 32 + MediaQuery.paddingOf(context).bottom),
            itemCount: list.length,
            onReorderItem: (from, to) => cubit.move(list[from], to),
            proxyDecorator: (child, _, _) => Material(
              color: hc.card,
              elevation: 6,
              shadowColor: const Color(0x33000000),
              borderRadius: BorderRadius.circular(14),
              child: child,
            ),
            itemBuilder: (_, i) {
              final c = list[i];
              return Material(
                key: ValueKey(c.key),
                color: hc.card,
                borderRadius: corners(i),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    Li(
                      leading: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 8,
                        children: [
                          ReorderableDragStartListener(
                            index: i,
                            child: Semantics(
                              label: 'Reorder ${c.full}',
                              child: SizedBox(
                                width: 28,
                                height: 44,
                                child: Icon(Icons.drag_indicator_rounded, size: 18, color: hc.faint),
                              ),
                            ),
                          ),
                          Dot(c.of(context)),
                        ],
                      ),
                      title: c.full,
                      value: plural(state.payments[c.key] ?? 0, 'payment'),
                      padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
                      onTap: () => editCategory(context, c),
                      trailing: chevron,
                    ),
                    if (i < list.length - 1) const Divider(indent: 16, endIndent: 16),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}
