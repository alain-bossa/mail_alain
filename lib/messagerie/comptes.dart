// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

const _store = FlutterSecureStorage();

Future<List<Acc>> loadAccs() async {
  final s = await _store.read(key: 'accs');
  return s == null
      ? []
      : (jsonDecode(s) as List).map((e) => Acc.fromJson(e)).toList();
}

Future<void> saveAccs(List<Acc> l) => _store.write(
  key: 'accs',
  value: jsonEncode(l.map((e) => e.toJson()).toList()),
);

// ───────────── Moteur : comptes, IMAP, SMTP ─────────────
class Acc {
  String name, email, user, pass, imapHost, smtpHost;
  int imapPort, smtpPort;
  Acc(
      this.name,
      this.email,
      this.user,
      this.pass,
      this.imapHost,
      this.imapPort,
      this.smtpHost,
      this.smtpPort,
      );
  factory Acc.fromJson(Map<String, dynamic> j) =>
      Acc(j['n'], j['e'], j['u'], j['p'], j['ih'], j['ip'], j['sh'], j['sp']);
  Map<String, dynamic> toJson() => {
    'n': name,
    'e': email,
    'u': user,
    'p': pass,
    'ih': imapHost,
    'ip': imapPort,
    'sh': smtpHost,
    'sp': smtpPort,
  };
}

class Att {
  final String name, path;
  Att(this.name, this.path);
}

extension _Comptes on _HomeState {

  Acc _accOf(MimeMessage m) => _oa[m] ?? acc ?? accs.first;

  Future<void> _addAcc() async {
    final t = List.generate(6, (_) => TextEditingController());
    const lab = [
      'Nom affiché',
      'Adresse e-mail',
      'Mot de passe (ou mot de passe d’application)',
      'Identifiant (par défaut : l’adresse)',
      'Serveur IMAP (par défaut : imap.domaine)',
      'Serveur SMTP (par défaut : smtp.domaine)',
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Ajouter un compte'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 6; i++)
                  TextField(
                    controller: t[i],
                    obscureText: i == 2,
                    decoration: InputDecoration(labelText: lab[i]),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final e = t[1].text.trim(), dom = e.split('@').last;
    final a = Acc(
      t[0].text.isEmpty ? e : t[0].text,
      e,
      t[3].text.isEmpty ? e : t[3].text,
      t[2].text,
      t[4].text.isEmpty ? 'imap.$dom' : t[4].text,
      993,
      t[5].text.isEmpty ? 'smtp.$dom' : t[5].text,
      587,
    );
    await _run(() async {
      await imap(a, (c) async {});
      accs.add(a);
      await saveAccs(accs);
      setState(() {});
    });
    if (accs.contains(a)) {
      await _folders(a);
      if (mounted && acc == null && !unified && local == null) {
        unawaited(_openUnified());
      }
    }
  }

  Future<String?> _ask(String title, [String init = '']) {
    final t = TextEditingController(text: init);
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(controller: t, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, t.text.trim()),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
  Mailbox _boxOf(MimeMessage m) {
    final direct = _ob[m] ?? box;
    if (direct != null) return direct;
    final a = _accOf(m);
    final fl = folders[a];
    if (fl != null && fl.isNotEmpty) {
      return fl.firstWhere((x) => x.isInbox, orElse: () => fl.first);
    }
    return Mailbox(
      encodedName: 'INBOX',
      encodedPath: 'INBOX',
      flags: const [],
      pathSeparator: '/',
    );
  }
}
