// About & privacy: what the app is, what it keeps, where to find the author.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/routing/routes.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/dialog.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/core/ui/snack.dart';
import 'package:tracker/ui/settings/view_models/about_cubit.dart';
import 'package:tracker/utils/format.dart';

const _repo = 'github.com/VasuGajjar/hisaab';
const _me = 'github.com/VasuGajjar';
const _coffee = 'buymeacoffee.com/vasugajjar';

/// Opens [url]; when nothing can (or off Android), copies [copy] instead.
Future<void> _open(BuildContext context, String url, String copy) async {
  if (await context.read<AboutCubit>().open(url) || !context.mounted) return;
  await Clipboard.setData(ClipboardData(text: copy));
  if (context.mounted) toast(context, 'Copied $copy');
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) => BlocBuilder<AboutCubit, AboutState>(
    builder: (context, s) {
      final hc = context.hc, n = s.counts;
      // A link row; mono [sub] is the address itself, so that's what gets copied.
      Li out(String title, String sub, String url, {bool mono = true, Widget? leading}) => Li(
        title: title,
        sub: sub,
        subMono: mono,
        leading: leading,
        trailing: Icon(Icons.north_east_rounded, size: 18, color: hc.faint),
        padding: const EdgeInsets.fromLTRB(16, 8, 14, 8),
        onTap: () => _open(context, url, mono ? sub : url),
      );

      return SubPage('About', [
        const SizedBox(height: 8),
        HCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: [
                Row(
                  spacing: 14,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.asset('assets/logo/hisaab.png', width: 56, height: 56, excludeFromSemantics: true),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          const Text('Hisaab', style: T.tl),
                          Text('UPI expense tracker for Android', style: T.s.copyWith(color: hc.muted)),
                          if (s.version case final v?) Text('Version $v', style: T.monoS.copyWith(color: hc.faint)),
                        ],
                      ),
                    ),
                  ],
                ),
                Text(
                  'Reads your bank SMS as they arrive and files each payment in a ledger on this phone.',
                  style: T.b.copyWith(color: hc.muted),
                ),
              ],
            ),
          ),
        ),
        const SecLabel('On this phone only'),
        CardGroup([
          const Li(
            title: 'No internet permission',
            sub: "The installed app can't reach the internet, so nothing can be uploaded.",
          ),
          const Li(title: 'No account, no server', sub: 'Everything is one database on this phone.'),
          const Li(
            title: 'No cloud backup',
            sub:
                'Android backup is off for Hisaab, so nothing is copied to Google Drive, and uninstalling deletes '
                'everything. Back up to a file to keep a copy.',
          ),
          const Li(
            title: 'Only bank payment SMS are kept',
            sub:
                'Each SMS with an amount is checked for a bank name; anything else is dropped and never stored. OTPs are skipped.',
          ),
          Li(
            title: s.keepRaw ? 'Raw SMS kept for 30 days' : 'Raw SMS not kept',
            sub: 'Unreadable ones stay until you fill them in.',
          ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
          child: Text(
            'Stored now: ${plural(n.txns, 'transaction')} · ${plural(n.sms, 'raw SMS')} · ${plural(n.payees, 'payee')}'
                .replaceAll('raw SMSs', 'raw SMS'),
            style: T.s.merge(T.num).copyWith(color: hc.muted),
          ),
        ),
        const SecLabel('Project'),
        CardGroup([
          out('Source code', _repo, 'https://$_repo'),
          out('Licence', 'MIT · free to use and change', 'https://$_repo/blob/main/LICENSE', mono: false),
        ]),
        const SecLabel('Developer'),
        CardGroup([
          out(
            'Vasu Gajjar',
            _me,
            'https://$_me',
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: hc.fill,
              child: Text('VG', style: T.l.copyWith(color: hc.ink)),
            ),
          ),
          out(
            'Support me',
            _coffee,
            'https://$_coffee',
            // Avatar-wide, so both titles line up.
            leading: SizedBox(width: 36, child: Icon(Icons.local_cafe_outlined, size: 20, color: hc.muted)),
          ),
        ]),
        const SecLabel('Help'),
        CardGroup([out('Report a problem', 'Opens an issue on GitHub', 'https://$_repo/issues/new', mono: false)]),
        const Note(
          "If a bank SMS isn't read, paste its text in the issue with the account number and balance removed.",
          padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
        ),
        const Note(
          "Links open in your browser. Hisaab itself can't reach the internet.",
          padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
          faint: true,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: hc.up),
            onPressed: () => _wipe(context),
            child: const Text('Delete all data'),
          ),
        ),
      ]);
    },
  );

  Future<void> _wipe(BuildContext context) async {
    final cubit = context.read<AboutCubit>();
    final sure = await confirm(
      context,
      title: 'Delete all data?',
      text:
          "Every transaction, rule, category change and setting is deleted from this phone. It can't be undone; back up first to keep a copy.",
      action: 'Delete',
      danger: true,
    );
    if (!sure || !context.mounted) return;
    cubit.wipe();
    restart(context, Routes.onboarding());
  }
}
