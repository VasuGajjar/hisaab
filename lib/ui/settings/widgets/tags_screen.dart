// Tags: rename or delete the tags on your payments.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/dialog.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/core/ui/snack.dart';
import 'package:tracker/ui/settings/view_models/tags_cubit.dart';
import 'package:tracker/utils/format.dart';

class TagsScreen extends StatelessWidget {
  const TagsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<TagsCubit>();
    return BlocBuilder<TagsCubit, TagsState>(
      builder: (context, s) => SubPage('Tags', [
        const Note('Tap a tag to rename it. New tags are added on a payment, under Tags.'),
        if (s.tags.isEmpty)
          const EmptyState(
            title: 'No tags yet',
            text: 'Tag payments like #office or #trip-goa to find and total them later.',
          )
        else
          CardGroup([
            for (final (tag, n) in s.tags)
              Li(
                title: '#$tag',
                value: plural(n, 'payment'),
                padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                onTap: () async {
                  final v = await askText(context, 'Rename #$tag', [('Tag', tag)], action: 'Save', initial: [tag]);
                  if (v != null) cubit.rename(tag, v.first);
                },
                trailing: RowAction('Delete', () {
                  cubit.delete(tag);
                  toast(context, '#$tag taken off ${plural(n, 'payment')}');
                }, semanticLabel: 'Delete tag $tag'),
              ),
          ]),
      ]),
    );
  }
}
