import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:file_picker/file_picker.dart' show FilePicker, FileType;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter_quill/flutter_quill.dart'
    show
    ChangeSource,
    Document,
    FlutterQuillLocalizations,
    QuillController,
    QuillEditor,
    QuillEditorConfig,
    QuillSimpleToolbar,
    QuillSimpleToolbarConfig;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:vsc_quill_delta_to_html/vsc_quill_delta_to_html.dart'
    show ConverterOptions, QuillDeltaToHtmlConverter;
import 'package:url_launcher/url_launcher.dart';

import 'agenda/agenda.dart';
import 'contacts/contacts.dart';
import 'bibliotheques/glisser_deposer/drag_out.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/gestures.dart'
    show LongPressGestureRecognizer, PointerDeviceKind;
import 'package:open_filex/open_filex.dart' show OpenFilex, ResultType;

part 'bibliotheques/utilitaires.dart';
part 'contacts/liaison_messagerie.dart';
part 'messagerie/actions.dart';
part 'messagerie/citation.dart';
part 'messagerie/comptes.dart';
part 'messagerie/decodage.dart';
part 'messagerie/dossiers.dart';
part 'messagerie/dossiers_locaux.dart';
part 'messagerie/envoi.dart';
part 'messagerie/etiquettes.dart';
part 'messagerie/imap.dart';
part 'messagerie/lecture.dart';
part 'messagerie/liste.dart';
part 'messagerie/pieces_jointes.dart';
part 'messagerie/redaction.dart';
part 'messagerie/redaction_externe.dart';
part 'messagerie/reglages.dart';
part 'messagerie/selection.dart';
part 'messagerie/cache_liste.dart';
part 'messagerie/indesirables.dart';

void main(List<String> args) {
  final composeFromEnvironment =
  Platform.environment['COURRIER_COMPOSE_PAYLOAD'];
  final composeIdx = args.indexOf('--compose');
  final composePayload =
  (composeFromEnvironment != null &&
      composeFromEnvironment.trim().isNotEmpty)
      ? composeFromEnvironment
      : (composeIdx != -1 && composeIdx + 1 < args.length
      ? args[composeIdx + 1]
      : null);
  if (composePayload != null && composePayload.isNotEmpty) {
    runApp(_ComposeApp(payloadPath: composePayload));
    return;
  }
  runApp(
    MaterialApp(
      title: 'Courrier',
      localizationsDelegates: FlutterQuillLocalizations.localizationsDelegates,
      supportedLocales: FlutterQuillLocalizations.supportedLocales,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF1B63D6),
        visualDensity: VisualDensity.compact,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF1B63D6),
        visualDensity: VisualDensity.compact,
      ),
      home: const Home(),
    ),
  );
}

// ───────────── Fenêtre principale ─────────────
class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<ContactList> lists = [];
  List<Sig> sigs = defaultSigs();
  bool reading = false;
  List<Acc> accs = [];
  final Set<String> junk = <String>{};
  final folders = <Acc, List<Mailbox>>{};
  final _cache = <String, MimeMessage>{};
  Acc? acc;
  Mailbox? box;
  List<MimeMessage> msgs = [];
  MimeMessage? sel, full;
  String q = '';
  double frac = .42;
  bool busy = false;
  Timer? _timer;
  int _maxUid = 0;
  int tab = 0;
  bool unified = false;
  final _oa = <MimeMessage, Acc>{};
  final _ob = <MimeMessage, Mailbox>{};
  Directory? local;
  LNode? lroot;
  bool fileMove = false;
  bool allFolders = false;
  final _lf = <MimeMessage, File>{};
  final _fold = <String>{};
  String listMode = 'table';
  String sortBy = 'date';
  bool sortAsc = false;
  List<Contact> contacts = [];
  Map<String, String> _mailTags = {};
  String? _tagFilter;
  final _unseen = <String, int>{};
  final _marked = <MimeMessage>{};
  MimeMessage? _anchor;
  final FocusNode _qFocus = FocusNode();
  int _pfGen = 0;
  List<MimeMessage> _view = [];
  bool _prefetching = false;
  final _draftWindows = <OverlayEntry>[];
  bool sideOpen = true;
  double sideW = 270;
  bool get _narrow => MediaQuery.sizeOf(context).width < 700;

  String _appRootPath = '.';
  String get _rootPath => _appRootPath;
  String agendaView = 'month';
  bool foldAccs = true;

  Future<void> _initStoragePath() async {
    if (Platform.isAndroid || Platform.isIOS) {
      final dir = await getApplicationDocumentsDirectory();
      _appRootPath = '${dir.path}${Platform.pathSeparator}Courrier locaux';
      return;
    }
    final h =
        Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        '.';
    _appRootPath = '$h${Platform.pathSeparator}Courrier locaux';
  }

  bool _ready = false;

  @override
  void initState() {
    super.initState();
    final v = WidgetsBinding.instance.platformDispatcher.views.first;
    sideOpen = v.physicalSize.width / v.devicePixelRatio >= 700;
    unawaited(_initAsync());
  }

  Future<void> _initAsync() async {
    await _initStoragePath();
    if (!mounted) return;

    lroot = _scan(Directory(_rootPath)..createSync(recursive: true));
    _loadSettings();
    _loadMailTags();
    _loadRemoteAllowlist();
    _loadJunk();
    contacts = loadContacts(_rootPath);
    lists = loadLists(_rootPath);
    _cleanTmp();
    setState(() => _ready = true);

    _timer = Timer.periodic(const Duration(minutes: 2), (_) => _sync());
    final l = await loadAccs();
    if (!mounted) return;

    // 1) Affichage immédiat à partir du cache
    for (final a in l) {
      final fl = _loadFolders(a);
      if (fl != null) folders[a] = fl;
    }
    setState(() {
      accs = l;
      if (foldAccs) _fold.addAll(l.map((a) => a.email));
    });
    if (l.isNotEmpty && acc == null && local == null) _showCachedUnified();

    // 2) Mise à jour réseau en arrière-plan : messages d'abord, puis dossiers
    if (unified) await _sync();
    await Future.wait(l.map(_folders));
    if (mounted && l.isNotEmpty && !unified && acc == null && local == null) {
      await _openUnified(); // premier lancement, sans cache
    }
  }

  @override
  void dispose() {
    for (final entry in _draftWindows) {
      entry.remove();
    }
    _draftWindows.clear();
    _qFocus.dispose();
    _timer?.cancel();
    super.dispose();
  }

  final Set<String> _allowedRemoteSenders = <String>{};
  final Set<String> _allowRemoteOnce = <String>{};

  File get _remoteAllowFile =>
      File('$_rootPath${Platform.pathSeparator}remote_images_allowlist.json');

  String _senderKey(MimeMessage m) {
    final addr = m.from?.isNotEmpty == true ? m.from!.first.email : '';
    return addr.trim().toLowerCase();
  }

  String _msgRemoteKey(MimeMessage m) => _tagKey(m);

  void _saveRemoteAllowlist() {
    try {
      final list = _allowedRemoteSenders.toList()..sort();
      _remoteAllowFile.parent.createSync(recursive: true);
      _remoteAllowFile.writeAsStringSync(jsonEncode(list));
      debugPrint('RemoteAllow saved (${list.length}) -> ${_remoteAllowFile.path}');
    } catch (e) {
      debugPrint('RemoteAllow save ERROR: $e');
    }
  }

  void _loadRemoteAllowlist() {
    try {
      if (!_remoteAllowFile.existsSync()) return;
      final raw = jsonDecode(_remoteAllowFile.readAsStringSync());
      if (raw is! List) return;
      _allowedRemoteSenders
        ..clear()
        ..addAll(
          raw
              .map((e) => e.toString().trim().toLowerCase())
              .where((e) => e.isNotEmpty),
        );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final cs = Theme.of(context).colorScheme;
    final narrow = _narrow;
    final mail = _buildMail(context);

    final stack = IndexedStack(
      index: tab,
      sizing: StackFit.expand,
      children: [
        mail,
        CalendarPage(dir: _rootPath, active: tab == 1, initialView: agendaView),
        ContactsPage(
          lists: lists,
          onListsChanged: (l) {
            setState(() => lists = l);
            saveLists(_rootPath, l);
          },
          active: tab == 2,
          contacts: contacts,
          onChanged: (l) {
            setState(() => contacts = l);
            saveContacts(_rootPath, l);
          },
          onWrite: (to) {
            setState(() => tab = 0);
            _compose(to: to);
          },
        ),
      ],
    );

    const tabs = [
      (0, Icons.mail_outline, 'Courrier'),
      (1, Icons.calendar_month_outlined, 'Calendrier'),
      (2, Icons.contacts_outlined, 'Contacts'),
    ];

    Widget tabButton((int, IconData, String) t) => IconButton(
      tooltip: t.$3,
      isSelected: tab == t.$1,
      style: tab == t.$1
          ? IconButton.styleFrom(backgroundColor: cs.primaryContainer)
          : null,
      icon: Icon(t.$2),
      onPressed: () => setState(() => tab = t.$1),
    );

    // ── Petit écran : barre d'icônes en bas ──
    if (narrow) {
      final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
      final inReader = tab == 0 && reading && sel != null;
      return PopScope(
        canPop: !(tab == 0 && (inReader || sideOpen)),
        onPopInvokedWithResult: (didPop, _) {
          if (didPop || tab != 0) return;
          setState(() {
            if (inReader) {
              reading = false;
            } else {
              sideOpen = false;
            }
          });
        },
        child: Scaffold(
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Expanded(child: stack),
                if (!keyboard) ...[
                  const Divider(height: 1),
                  Material(
                    color: cs.secondaryContainer.withOpacity(.35),
                    child: SafeArea(
                      top: false,
                      child: SizedBox(
                        height: 52,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            for (final t in tabs) tabButton(t),
                            IconButton(
                              tooltip: 'Réglages',
                              icon: const Icon(Icons.settings_outlined),
                              onPressed: _settings,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    // ── Grand écran : disposition actuelle ──
    final rail = Material(
      color: cs.secondaryContainer.withOpacity(.35),
      child: SizedBox(
        width: 56,
        child: Column(
          children: [
            const SizedBox(height: 8),
            for (final t in tabs)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: tabButton(t),
              ),
            const Spacer(),
            IconButton(
              tooltip: 'Réglages',
              icon: const Icon(Icons.settings_outlined),
              onPressed: _settings,
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    return Scaffold(
      body: Row(
        children: [
          rail,
          const VerticalDivider(width: 1),
          Expanded(child: stack),
        ],
      ),
    );
  }
}
