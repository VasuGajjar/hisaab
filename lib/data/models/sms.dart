// An SMS, the banks SMS are matched against, and what an inbox holds of each.
// Pure Dart (no Flutter), like the parser that reads them.

/// One SMS as the phone hands it over.
typedef Sms = ({String sender, String body, DateTime at});

/// A bank, known by [ids] inside a sender ID ('JD-AXISBK-S' has AXIS) or
/// by [words] in an SMS's text ('…your Axis Bank a/c').
class Bank {
  const Bank(this.name, this.ids, this.words, {this.dupOnly = false});
  final String name;

  /// Letters (or digits, for a phone number) a sender ID contains.
  final List<String> ids;

  /// Whole words in the text, any case.
  final List<String> words;

  /// A wallet that echoes a bank's SMS: read only to spot duplicates.
  final bool dupOnly;
}

/// One bank (or wallet) seen in an inbox, for onboarding.
class Found {
  Found(this.bank);
  final Bank bank;

  /// Account numbers (last digits) its SMS mention.
  final accounts = <String>{};
  int count = 0;
}
