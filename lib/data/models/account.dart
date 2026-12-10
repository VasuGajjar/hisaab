// One of your accounts, and the banks and payees around them.
import 'package:tracker/data/services/sms_parser.dart';

/// One of your accounts; [label] is how payments show it.
typedef Account = ({int id, String bank, String last4, String alias, String label});

/// A bank SMS are matched against: whether it's read, whether you added it,
/// and the accounts seen for it.
typedef BankEntry = ({Bank bank, bool on, bool added, List<String> accounts});

/// A message format learned by filling in an unreadable SMS: its shape,
/// which way the money goes, who it's from or to.
typedef LearnedFormat = ({String shape, bool inflow, String name});

/// A payee, with how many payments went to or came from it.
typedef Payee = ({int id, String name, String key, int count});
