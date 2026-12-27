// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

// ── À personnaliser : texte de la rubrique « À propos » ──
const _appName = 'Mail_Alain';
const _appVersion = '1.0';
const _aboutAuthor = 'Alain CRESSOT';
const _aboutText =
    'Mail_Alain est un client de messagerie, d’agenda et de contacts, '
    'conçu pour lire et classer son courrier simplement, sur ordinateur '
    'comme sur smartphone.\n\n'
    'Les messages classés dans les dossiers locaux restent sur votre appareil.';

/// Signature : un nom (affiché dans la liste) et un texte ; {nom} est remplacé
/// par le nom du compte expéditeur.
class Sig {
  String name, text;
  Sig(this.name, this.text);
  Map<String, dynamic> toJson() => {'name': name, 'text': text};
  factory Sig.fromJson(Map<String, dynamic> j) =>
      Sig((j['name'] ?? '').toString(), (j['text'] ?? '').toString());
}

List<Sig> defaultSigs() => [
  Sig('Cordialement', 'Cordialement,\n{nom}'),
  Sig('Bien cordialement', 'Bien cordialement,\n{nom}'),
  Sig('Bien à vous', 'Bien à vous,\n{nom}'),
  Sig('Amicalement', 'Amicalement,\n{nom}'),
];

const _helpSections = <(String, String)>[
  (
  'Dossiers et comptes',
  '• « Boîte regroupée » rassemble la boîte de réception de tous vos comptes.\n'
      '• Touchez un dossier pour l’ouvrir. Appui long (ou clic droit) : nouveau dossier, renommer, supprimer.\n'
      '• Les dossiers locaux sont enregistrés sur votre appareil. Leur menu permet d’importer ou d’exporter des fichiers .eml.\n'
      '• Le bouton menu (en haut à gauche) masque ou affiche la colonne des dossiers ; sur grand écran, tirez sa séparation pour la redimensionner.',
  ),
  (
  'Lire et classer',
  '• Appui long (ou clic droit) sur un message : étiquette colorée, ou « Exporter en .eml… ».\n'
      '• Le bouton « Étiquettes » de la barre permet de ne voir qu’une étiquette ; choisissez « Toutes les étiquettes » pour revenir à la liste complète.\n'
      '• Sur ordinateur, glissez un message vers un dossier pour le classer. Sur smartphone, utilisez « Déplacer » ou le classement dans un dossier local.\n'
      '• Les images distantes sont bloquées par défaut pour protéger votre vie privée : le bandeau jaune permet de les afficher.\n'
      '• Sur smartphone, pincez le message avec deux doigts pour zoomer ; le bouton « % » rétablit 100 %.',
  ),
  (
  'Écrire',
  '• « Répondre », « Répondre à tous » et « Transférer » reprennent le message cité.\n'
      '• La liste déroulante à côté de l’expéditeur insère une signature (modifiable dans Réglages > Signatures).\n'
      '• « Enregistrer le brouillon » le range dans le dossier Brouillons du compte.\n'
      '• Un envoi planifié n’a lieu que si l’application reste ouverte.',
  ),
  (
  'Agenda et contacts',
  '• Agenda : connectez-vous à Google (identifiant client OAuth « Application de bureau »). Vues Semaine, Mois et Agenda.\n'
      '• Contacts : importez un fichier .vcf ou synchronisez avec Google Contacts.',
  ),
];

extension _Reglages on _HomeState {

  File get _setFile => File('$_rootPath${Platform.pathSeparator}reglages.json');

  void _loadSettings() {
    try {
      final j = jsonDecode(_setFile.readAsStringSync());
      listMode = j['mode'] ?? (j['short'] == true ? 'short' : 'table');
      final av = (j['agenda'] ?? 'month').toString();
      agendaView = const ['month', 'week', 'agenda'].contains(av) ? av : 'month';
      foldAccs = j['fold'] != false;
      final raw = j['sigs'];
      if (raw is List) {
        sigs = raw
            .map((e) => Sig.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (_) {}
  }

  void _saveSettings() {
    try {
      _setFile.writeAsStringSync(
        jsonEncode({
          'mode': listMode,
          'agenda': agendaView,
          'fold': foldAccs,
          'sigs': sigs.map((s) => s.toJson()).toList(),
        }),
      );
    } catch (_) {}
  }

  Future<void> _settings() => showDialog<void>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) {
        void pick(String v) {
          set(() => listMode = v);
          setState(() {});
          _saveSettings();
        }

        const desc = {
          'table':
          'Colonnes Sujet, Correspondants, Date (tri en touchant l’en-tête).',
          'long': 'Objet, expéditeur et date, sur deux lignes.',
          'short': 'Uniquement l’objet, sur une seule ligne.',
        };
        Widget head(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 4),
          child: Text(
            t,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: Theme.of(d).colorScheme.primary,
            ),
          ),
        );

        return AlertDialog(
          title: const Text('Réglages'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  head('Messagerie'),
                  const Text('Affichage de la liste des messages'),
                  const SizedBox(height: 6),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    expandedInsets: EdgeInsets.zero,
                    segments: const [
                      ButtonSegment(value: 'table', label: Text('Tableau')),
                      ButtonSegment(value: 'long', label: Text('Long')),
                      ButtonSegment(value: 'short', label: Text('Court')),
                    ],
                    selected: {listMode},
                    onSelectionChanged: (s) => pick(s.first),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 4),
                    child: Text(
                      desc[listMode] ?? '',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(d).colorScheme.outline,
                      ),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: const Icon(Icons.draw_outlined),
                    title: const Text('Signatures'),
                    subtitle: Text('${sigs.length} signature(s)'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await _editSigs();
                      set(() {});
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: const Icon(Icons.block, color: Color(0xFFB8860B)),
                    title: const Text('Expéditeurs indésirables'),
                    subtitle: Text('${junk.length} entrée(s)'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await _manageJunk();
                      set(() {});
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Afficher les dossiers des comptes au démarrage'),
                    subtitle: const Text('Sinon, seuls les noms des comptes sont visibles ; touchez-en un pour le déplier.'),
                    value: !foldAccs,
                    onChanged: (v) {
                      set(() => foldAccs = !v);
                      setState(() {
                        if (foldAccs) {
                          _fold.addAll(accs.map((a) => a.email));
                        } else {
                          _fold.removeAll(accs.map((a) => a.email));
                        }
                      });
                      _saveSettings();
                    },
                  ),
                  head('Agenda'),
                  const Text('Vue affichée au démarrage'),
                  const SizedBox(height: 6),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    expandedInsets: EdgeInsets.zero,
                    segments: const [
                      ButtonSegment(value: 'month', label: Text('Mois')),
                      ButtonSegment(value: 'week', label: Text('Semaine')),
                      ButtonSegment(value: 'agenda', label: Text('Agenda')),
                    ],
                    selected: {agendaView},
                    onSelectionChanged: (s) {
                      set(() => agendaView = s.first);
                      setState(() {});
                      _saveSettings();
                    },
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: const Icon(Icons.help_outline),
                    title: const Text('Aide'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _help,
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: const Icon(Icons.info_outline),
                    title: const Text('À propos'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _about,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Fermer'),
            ),
          ],
        );
      },
    ),
  );

  Future<void> _editSigs() => showDialog<void>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) {
        Future<void> edit(int? i) async {
          final r = await _sigDialog(i == null ? null : sigs[i]);
          if (r == null) return;
          if (i == null) {
            sigs.add(r);
          } else {
            sigs[i] = r;
          }
          _saveSettings();
          set(() {});
        }

        return AlertDialog(
          title: const Text('Signatures'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Proposées dans la fenêtre de rédaction. '
                        '{nom} est remplacé par le nom du compte expéditeur.',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  if (sigs.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Aucune signature.'),
                    ),
                  for (var i = 0; i < sigs.length; i++)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(sigs[i].name),
                      subtitle: Text(
                        sigs[i].text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => edit(i),
                      trailing: IconButton(
                        tooltip: 'Supprimer',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () {
                          sigs.removeAt(i);
                          _saveSettings();
                          set(() {});
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                sigs = defaultSigs();
                _saveSettings();
                set(() {});
              },
              child: const Text('Valeurs par défaut'),
            ),
            TextButton(
              onPressed: () => edit(null),
              child: const Text('Ajouter'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Fermer'),
            ),
          ],
        );
      },
    ),
  );

  Future<Sig?> _sigDialog(Sig? s) {
    final n = TextEditingController(text: s?.name ?? '');
    final t = TextEditingController(text: s?.text ?? '');
    return showDialog<Sig>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(s == null ? 'Nouvelle signature' : 'Modifier la signature'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: n,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Nom (affiché dans la liste)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: t,
                  minLines: 4,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: 'Texte',
                    helperText: '{nom} = nom du compte expéditeur',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              final txt = t.text.trimRight();
              if (txt.trim().isEmpty) return;
              final name = n.text.trim().isEmpty
                  ? txt.split('\n').first.trim()
                  : n.text.trim();
              Navigator.pop(d, Sig(name, txt));
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

  Future<void> _help() => showDialog<void>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Aide'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final s in _helpSections) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 4),
                  child: Text(
                    s.$1,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(s.$2, style: const TextStyle(fontSize: 13)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Fermer'),
        ),
      ],
    ),
  );

  Future<void> _about() => showDialog<void>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('À propos'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '$_appName  ·  version $_appVersion',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
              const SizedBox(height: 4),
              const Text('Auteur : $_aboutAuthor'),
              const SizedBox(height: 12),
              const Text(_aboutText),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Fermer'),
        ),
      ],
    ),
  );
}
