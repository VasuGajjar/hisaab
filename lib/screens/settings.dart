// Settings and the screens behind its rows.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/models/account.dart';
import 'package:tracker/data/services/platform_service.dart';
import 'package:tracker/utils/format.dart';
import 'package:tracker/config/dependencies.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/controls.dart';
import 'package:tracker/ui/core/ui/dialog.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/money.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/core/ui/sheet.dart';
import 'package:tracker/ui/core/ui/snack.dart';
import 'package:tracker/screens/entry.dart';
import 'package:tracker/screens/home.dart';
import 'package:tracker/screens/onboarding.dart';

String _plural(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Picks a range of days, then saves them as CSV where the user chooses.
Future<void> exportCsv(BuildContext context) async {
  final s = context.ledger, now = s.now();
  final range = await showDateRangePicker(
    context: context,
    firstDate: DateTime(2020),
    lastDate: now,
    initialDateRange: DateTimeRange(start: monthStart(now), end: now),
    helpText: 'Export which days?',
    saveText: 'Export',
  );
  if (range == null || !context.mounted) return;
  final name = 'hisaab-${_ymd(range.start)}-to-${_ymd(range.end)}.csv';
  final csv = s.backup.csv(range.start, dayStart(range.end).add(const Duration(days: 1)));
  final ok = await s.platform.saveFile(name, utf8.encode(csv));
  if (context.mounted) toast(context, ok ? 'Saved $name' : 'Not saved');
}

/// Saves everything (payments, categories, rules, settings) as one file
/// where the user picks. Uninstalling deletes the ledger; this file doesn't.
Future<void> backupData(BuildContext context) async {
  final s = context.ledger, name = 'hisaab-backup-${_ymd(s.now())}.db';
  final f = File('${(await getTemporaryDirectory()).path}/$name');
  if (f.existsSync()) f.deleteSync();
  s.backup.backupTo(f.path);
  final ok = await s.platform.saveFile(name, f.readAsBytesSync(), type: 'application/octet-stream');
  f.deleteSync();
  if (context.mounted) toast(context, ok ? 'Backed up to $name' : 'Not saved');
}

/// Replaces everything with a backup file the user picks (asking first if
/// there's a ledger to lose), reads the SMS that came in since, opens Home.
Future<void> importBackup(BuildContext context) async {
  final s = context.ledger;
  if (s.settings.onboarded) {
    final sure = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Import a backup?', style: T.h),
        content: const Text(
          "Everything on this phone is replaced with what's in the backup. Back up first to keep it.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Choose file')),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
  }
  final Uint8List? bytes;
  try {
    bytes = await s.platform.openFile();
  } on PlatformException {
    if (context.mounted) toast(context, "Couldn't read that file");
    return;
  }
  if (bytes == null) return;
  final f = File('${(await getTemporaryDirectory()).path}/import.db')..writeAsBytesSync(bytes);
  try {
    await s.backup.restoreFrom(f.path);
  } on FormatException catch (e) {
    if (context.mounted) toast(context, e.message);
    return;
  } finally {
    f.deleteSync();
  }
  await s.capture.catchUp(); // payments since the backup; notices SMS access not yet given on this install
  if (!context.mounted) return;
  toast(context, 'Backup imported');
  Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false);
}

/// Every currency in a sheet; the one picked is what amounts are shown in.
Future<void> _pickCurrency(BuildContext context) {
  final s = context.ledger;
  return showHSheet<void>(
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
                        s.settings.setCurrency(cur);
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
}

/// Rows on one card, a hairline between each.
Widget _group(List<Widget> rows) => HCard(
  child: Column(
    children: [
      for (final (i, r) in rows.indexed) ...[if (i > 0) const LiDivider(), r],
    ],
  ),
);

/// A text action in a row: Delete, Forget.
Widget _rowAction(
  BuildContext context,
  String label,
  VoidCallback onTap, {
  String? semanticLabel,
  bool danger = true,
}) =>
    // Its own node: inside a tappable row it would merge into the row's label.
    Semantics(
      container: true,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      button: true,
      onTap: semanticLabel == null ? null : onTap,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: danger ? context.hc.up : context.hc.accent,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600),
        ),
        child: Text(label),
      ),
    );

/// Pushed from Home's bar.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.ledger, at = s.settings.reminderAt;
    final banks = s.accounts.all.map((a) => a.bank).toSet();
    void go(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    Li link(String title, String? value, VoidCallback onTap) => Li(
      title: title,
      value: value,
      trailing: chevron,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
    );

    return LitePage(
      bar: const NavBar(title: 'Settings', leading: BackBtn()),
      body: ListView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          const SecLabel('Organise', top: 8),
          _group([
            link('Categories', '${cats.length}', () => go(const CategoriesScreen())),
            link('Tags', '${s.transactions.tagsInUse.length}', () => go(const TagsScreen())),
            link('Remembered payees', '${s.categories.ruleCount}', () => go(const RulesScreen())),
            link('Accounts', [...banks, 'Cash'].join(' · '), () => go(const OwnAccountsScreen())),
            link('Currency', currency.tag, () => _pickCurrency(context)),
          ]),
          const SecLabel('Capture'),
          _group([
            SwitchRow(
              title: 'Daily reminder',
              sub: '${time12(DateTime(2026, 1, 1, at.hour, at.minute))} · tap to change',
              value: s.settings.reminderOn,
              onChanged: (v) async {
                if (v && !await s.settings.requestNotifications()) {
                  if (context.mounted) toast(context, 'Allow notifications for Hisaab in Android settings first.');
                  return;
                }
                s.settings.reminderOn = v;
              },
              onTap: () async {
                final t = await showTimePicker(
                  context: context,
                  initialTime: at,
                  initialEntryMode: TimePickerEntryMode.input,
                );
                if (t != null) s.settings.reminderAt = t;
              },
            ),
            SwitchRow(
              title: 'Auto-file known payees',
              sub: '0 taps, with Undo',
              value: s.settings.autoFile,
              onChanged: (v) => s.settings.autoFile = v,
            ),
            SwitchRow(
              title: 'Keep raw SMS',
              sub: '30 days, then deleted',
              value: s.settings.keepRaw,
              onChanged: (v) => s.settings.keepRaw = v,
            ),
            link('Banks & SMS formats', '${s.accounts.banksOn} banks', () => go(const BanksScreen())),
          ]),
          const SecLabel('Data'),
          _group([
            link('Export CSV', null, () => exportCsv(context)),
            link('Back up to a file', 'everything', () => backupData(context)),
            link('Import a backup', null, () => importBackup(context)),
          ]),
          const SecLabel('About'),
          _group([
            link('About & privacy', 'repo, support', () => go(const AboutScreen())),
          ]),
          const Note(
            'Everything stays on this phone. No account needed.',
            padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
            faint: true,
          ),
        ],
      ),
    );
  }
}

/// A settings sub-page: back, title, an optional action, scrolling body.
class _Page extends StatelessWidget {
  const _Page(this.title, this.children, {this.action});
  final String title;
  final List<Widget> children;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) => LitePage(
    bar: NavBar(
      title: title,
      leading: const BackBtn(),
      actions: [if (action case (final l, final f)) BarAction(l, onPressed: f)],
    ),
    body: ListView(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 32 + MediaQuery.paddingOf(context).bottom),
      children: children,
    ),
  );
}

// ---------------------------------------------------------------------------
// About

const _repo = 'github.com/VasuGajjar/hisaab';
const _me = 'github.com/VasuGajjar';
const _coffee = 'buymeacoffee.com/vasugajjar';
final _version = PlatformService().appVersion(); // asked once

/// Opens [url]; when nothing can (or off Android), copies [copy] instead.
Future<void> _open(BuildContext context, String url, String copy) async {
  if (await context.ledger.settings.openUrl(url) || !context.mounted) return;
  await Clipboard.setData(ClipboardData(text: copy));
  if (context.mounted) toast(context, 'Copied $copy');
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, s = context.ledger, n = s.transactions.counts;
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

    return _Page('About', [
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
                        FutureBuilder(
                          future: _version,
                          builder: (_, v) => v.data == null
                              ? const SizedBox.shrink()
                              : Text('Version ${v.data}', style: T.monoS.copyWith(color: hc.faint)),
                        ),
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
      _group([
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
          title: s.settings.keepRaw ? 'Raw SMS kept for 30 days' : 'Raw SMS not kept',
          sub: 'Unreadable ones stay until you fill them in.',
        ),
      ]),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
        child: Text(
          'Stored now: ${_plural(n.txns, 'transaction')} · ${_plural(n.sms, 'raw SMS')} · ${_plural(n.payees, 'payee')}'
              .replaceAll('raw SMSs', 'raw SMS'),
          style: T.s.merge(T.num).copyWith(color: hc.muted),
        ),
      ),
      const SecLabel('Project'),
      _group([
        out('Source code', _repo, 'https://$_repo'),
        out('Licence', 'MIT · free to use and change', 'https://$_repo/blob/main/LICENSE', mono: false),
      ]),
      const SecLabel('Developer'),
      _group([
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
      _group([
        out('Report a problem', 'Opens an issue on GitHub', 'https://$_repo/issues/new', mono: false),
      ]),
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
  }

  Future<void> _wipe(BuildContext context) async {
    final s = context.ledger;
    final sure = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete all data?', style: T.h),
        content: const Text(
          "Every transaction, rule, category change and setting is deleted from this phone. It can't be undone; back up first to keep a copy.",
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
    );
    if (sure != true || !context.mounted) return;
    s.backup.wipe();
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const OnboardingScreen()), (_) => false);
  }
}

// ---------------------------------------------------------------------------
// Banks & learned formats

class BanksScreen extends StatelessWidget {
  const BanksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.ledger, formats = s.accounts.learnedFormats;
    return _Page(
      'Banks & SMS formats',
      action: ('Add', () => addBank(context)),
      [
        const Note(
          'An SMS is read when its sender ID or text names one of these banks, like JD-AXISBK or “…your Axis Bank a/c”, '
          'and it reads as a payment. Everything else is dropped and never stored.',
        ),
        const SecLabel('Banks', top: 8),
        _group([
          for (final b in s.accounts.bankList)
            Li(
              title: b.bank.name,
              sub: b.bank.dupOnly
                  ? 'Only used to spot duplicates'
                  : b.accounts.isNotEmpty
                  ? b.accounts.map((l) => '••$l').join(' · ')
                  : b.added
                  ? 'Known by ${b.bank.words.join(', ')}'
                  : 'No SMS seen yet',
              subMono: b.accounts.isNotEmpty,
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
              onTap: () => s.accounts.setBankOn(b.bank.name, !b.on),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (b.added)
                    _rowAction(
                      context,
                      'Remove',
                      () => s.accounts.removeBank(b.bank.name),
                      semanticLabel: 'Remove ${b.bank.name}',
                    ),
                  HSwitch(value: b.on, onChanged: (v) => s.accounts.setBankOn(b.bank.name, v)),
                ],
              ),
            ),
        ]),
        const SecLabel('Learned formats'),
        if (formats.isEmpty)
          const Note(
            "None yet. When you fill in an SMS Hisaab couldn't read, it can learn that format and read the next ones by itself.",
          )
        else
          _group([
            for (final f in formats)
              Li(
                title: '${f.inflow ? 'Money in from' : 'Paid to'} ${f.name}',
                sub: f.shape,
                subMono: true,
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                trailing: _rowAction(
                  context,
                  'Forget',
                  () => s.accounts.forgetFormat(f.shape),
                  semanticLabel: 'Forget format for ${f.name}',
                ),
              ),
          ]),
      ],
    );
  }
}

/// Asks for a bank's name and what its SMS say, then reads them.
Future<void> addBank(BuildContext context) async {
  final s = context.ledger;
  final v = await askText(context, 'Add a bank', [
    ('Bank', 'e.g. Saraswat'),
    ('Known by', 'words or sender ID, e.g. Saraswat, SARBNK'),
  ]);
  if (v == null) return;
  if (v[0].isEmpty) {
    if (context.mounted) toast(context, 'Needs a bank name.');
    return;
  }
  s.accounts.addBank(v[0], v[1].isEmpty ? v[0] : v[1]);
  if (context.mounted) toast(context, 'SMS naming ${v[0]} will be read');
}

// ---------------------------------------------------------------------------
// Categories

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, s = context.ledger, list = cats;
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
        onReorderItem: (from, to) => s.categories.moveCat(list[from], to),
        proxyDecorator: (child, _, _) => Material(
          color: hc.card,
          elevation: 6,
          shadowColor: const Color(0x33000000),
          borderRadius: BorderRadius.circular(14),
          child: child,
        ),
        itemBuilder: (_, i) {
          final c = list[i], use = s.categories.catUsage(c);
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
                  value: _plural(use.payments, 'payment'),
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
  }
}

/// Adds a category ([c] null) or edits one: name and colour.
Future<void> editCategory(BuildContext context, Cat? c) {
  final style = c == null ? 'other' : context.ledger.categories.catStyle(c);
  return showHSheet<void>(context, (_) => _CatEditor(c, style));
}

class _CatEditor extends StatefulWidget {
  const _CatEditor(this.cat, this.style);
  final Cat? cat;

  /// The built-in category whose colour it uses.
  final String style;

  @override
  State<_CatEditor> createState() => _CatEditorState();
}

class _CatEditorState extends State<_CatEditor> {
  late final _name = TextEditingController(text: widget.cat?.full);
  late Cat _style = builtInCats.firstWhere((c) => c.key == widget.style, orElse: () => other);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Asks where its payments go, then deletes the category.
  Future<void> _delete() async {
    final s = context.ledger, c = widget.cat!, use = s.categories.catUsage(c);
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
                    ? '${_plural(use.payments, 'payment')}${use.rules > 0 ? ' and ${_plural(use.rules, 'payee rule')}' : ''} move to:'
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
    s.categories.deleteCat(c, to);
    toast(context, used ? '${c.full} deleted · moved to ${to.full}' : '${c.full} deleted');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, s = context.ledger;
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
              Wrap(
                spacing: 2,
                runSpacing: 2,
                children: [
                  for (final b in builtInCats)
                    pick(
                      b == _style,
                      '${b.full} colour',
                      Dot(b.of(context), size: 24),
                      () => setState(() => _style = b),
                    ),
                ],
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
                              s.categories.saveCat(key: widget.cat?.key, name: _name.text, style: _style);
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

// ---------------------------------------------------------------------------
// Tags

class TagsScreen extends StatelessWidget {
  const TagsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.ledger, tags = s.transactions.tagCounts;
    return _Page('Tags', [
      const Note('Tap a tag to rename it. New tags are added on a payment, under Tags.'),
      if (tags.isEmpty)
        const EmptyState(
          title: 'No tags yet',
          text: 'Tag payments like #office or #trip-goa to find and total them later.',
        )
      else
        _group([
          for (final (tag, n) in tags)
            Li(
              title: '#$tag',
              value: _plural(n, 'payment'),
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
              onTap: () async {
                final v = await askText(context, 'Rename #$tag', [('Tag', tag)], action: 'Save', initial: [tag]);
                if (v != null) s.transactions.renameTag(tag, v.first);
              },
              trailing: _rowAction(context, 'Delete', () {
                s.transactions.deleteTag(tag);
                toast(context, '#$tag taken off ${_plural(n, 'payment')}');
              }, semanticLabel: 'Delete tag $tag'),
            ),
        ]),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Remembered payees

class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.ledger, rules = s.categories.rulesList;
    return _Page('Remembered payees', [
      Note(
        s.settings.autoFile
            ? 'Payments to these payees are filed with no tap (Auto-file is on).'
            : 'Payments to these payees offer their category as the 1-tap choice.',
      ),
      if (rules.isEmpty)
        const EmptyState(
          title: 'No rules yet',
          text: 'Leave “Remember” on when you file a payment and its payee shows up here.',
        )
      else
        _group([
          for (final r in rules)
            Li(
              leading: Dot(r.cat.of(context)),
              title: r.name,
              sub: '→ ${r.cat.full} · ${_plural(r.count, 'payment')}',
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
              onTap: () async {
                final c = await pickCategory(context, selected: r.cat);
                if (c != null) s.categories.setRule(r.id, c);
              },
              trailing: _rowAction(context, 'Forget', () => s.categories.setRule(r.id, null), semanticLabel: 'Forget rule'),
            ),
        ]),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Accounts

class OwnAccountsScreen extends StatelessWidget {
  const OwnAccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, s = context.ledger, accounts = s.accounts.all, mine = s.accounts.payees(own: true);
    final add = TextStyle(fontWeight: FontWeight.w600, color: hc.accent);
    return _Page('Accounts', [
      const Note('Money moving between your own accounts is a transfer: never spend, never income.'),
      const SecLabel('Bank accounts', top: 8),
      _group([
        for (final a in accounts)
          Li(
            title: a.alias.isEmpty ? '${a.bank} ••${a.last4}' : a.alias,
            sub: a.alias.isEmpty ? null : '${a.bank} ••${a.last4}',
            subMono: true,
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
            onTap: () => _rename(context, a),
            trailing: _rowAction(
              context,
              a.alias.isEmpty ? 'Name it' : 'Rename',
              () => _rename(context, a),
              danger: false,
            ),
          ),
        Li(
          title: 'Add an account',
          sub: 'One with no SMS here: another bank, a wallet',
          titleStyle: add,
          onTap: () => _addAccount(context),
        ),
      ]),
      const SecLabel('Your UPI IDs'),
      _group([
        for (final p in mine)
          Li(
            title: p.name,
            sub: p.key.startsWith('name:') ? 'By name in the SMS' : p.key,
            subMono: !p.key.startsWith('name:'),
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
            trailing: _rowAction(context, 'Not me', () => s.accounts.setOwnPayee(p.id, false)),
          ),
        Li(
          title: 'Mark a payee as you',
          sub: 'e.g. your own UPI ID in another app',
          titleStyle: add,
          onTap: () => _pickPayee(context),
        ),
      ]),
    ]);
  }

  Future<void> _addAccount(BuildContext context) async {
    final s = context.ledger;
    // Digits last: askText gives the last field the number keyboard.
    final v = await askText(context, 'Add an account', [
      ('Bank or wallet', 'e.g. SBI'),
      ('Name (optional)', 'e.g. Salary, Joint'),
      ('Last digits', 'e.g. 1234'),
    ], keyboard: TextInputType.number);
    if (v == null) return;
    if (v[0].isEmpty || !RegExp(r'^\d{3,4}$').hasMatch(v[2])) {
      if (context.mounted) toast(context, 'Needs a bank and the last 3 or 4 digits.');
      return;
    }
    s.accounts.addAccount(v[0], v[2], v[1]);
  }

  /// A name to tell two accounts at one bank apart; blank clears it.
  Future<void> _rename(BuildContext context, Account a) async {
    final s = context.ledger;
    final v = await askText(
      context,
      '${a.bank} ••${a.last4}',
      [('Name', 'e.g. Salary, Joint')],
      action: 'Save',
      initial: [a.alias],
    );
    if (v != null) s.accounts.setAlias(a.id, v.first);
  }

  Future<void> _pickPayee(BuildContext context) async {
    final s = context.ledger, list = s.accounts.payees(own: false);
    final id = await showHSheet<int>(
      context,
      (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .6,
        maxChildSize: .95,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Which payee is you?', style: T.h),
            ),
            if (list.isEmpty) const Note('No payees yet.'),
            for (final p in list)
              Li(
                title: p.name,
                sub: '${p.key.startsWith('name:') ? 'By name' : p.key} · ${_plural(p.count, 'payment')}',
                padding: const EdgeInsets.symmetric(vertical: 4),
                onTap: () => Navigator.pop(c, p.id),
              ),
          ],
        ),
      ),
    );
    if (id == null) return;
    s.accounts.setOwnPayee(id, true);
    if (context.mounted) toast(context, 'Payments with them now count as transfers');
  }
}
