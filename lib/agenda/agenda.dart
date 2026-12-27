import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../bibliotheques/google_auth.dart';


part 'agenda_calcul.dart';
part 'agenda_google.dart';
part 'agenda_modele.dart';
part 'agenda_vues.dart';

class CalendarPage extends StatefulWidget {
  final String dir; // répertoire où est enregistré calendrier.json
  final bool active; // onglet affiché (sert à gérer le bouton « retour » d'Android)
  final String initialView; // 'month', 'week' ou 'agenda' (réglable dans Réglages)
  const CalendarPage({super.key, required this.dir, this.active = true, this.initialView = 'month'});
  @override
  State<CalendarPage> createState() => _CalState();
}

class _CalState extends State<CalendarPage> {
  // hauteur d'une heure
  List<Cal> cals = [Cal('local', 'Calendrier local', 0xFF1B63D6)];

  List<Ev> evs = [];

  DateTime day = _d(DateTime.now());

  DateTime mini = DateTime(DateTime.now().year, DateTime.now().month, 1);

  String view = 'month';

  final _sc = ScrollController(initialScrollOffset: 7 * _hh);

  final g = GoogleAuth.shared;

  bool gon = false, syncing = false;

  DateTime? lastSync;

  String? gerr;

  Timer? _timer;

  final Set<String> _hiddenGoogleCals = <String>{};

  bool sideOpen = true;

  double sideW = 300;

  @override
  void initState() {
    super.initState();
    view = widget.initialView;
    final v = WidgetsBinding.instance.platformDispatcher.views.first;
    if (v.physicalSize.width / v.devicePixelRatio < 700) {
      sideOpen = false; // petit écran : panneau masqué
    }
    _load().then((_) async {
      if (await g.restore()) {
        gon = true;
        _sync(quiet: true);
      }
    });
    _timer = Timer.periodic(const Duration(minutes: 5), (_) => _sync(quiet: true));
  }

  @override
  void didUpdateWidget(CalendarPage old) {
    super.didUpdateWidget(old);
    if (old.initialView != widget.initialView) view = widget.initialView;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _narrow => MediaQuery.sizeOf(context).width < 700;

  Widget _resizer(ColorScheme cs, double maxW) => MouseRegion(
    cursor: SystemMouseCursors.resizeColumn,
    child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (d) =>
          setState(() => sideW = (sideW + d.delta.dx).clamp(220.0, maxW)),
      child: Container(
        width: 16,
        alignment: Alignment.center,
        child: Container(width: 5, color: cs.outlineVariant),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final narrow = _narrow;
    final maxSide = MediaQuery.sizeOf(context).width * .5;
    final titleStyle = Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600);

    final toggle = IconButton(
      tooltip: sideOpen ? 'Masquer le panneau' : 'Afficher le panneau',
      icon: Icon(sideOpen ? Icons.menu_open : Icons.menu),
      onPressed: () => setState(() => sideOpen = !sideOpen),
    );
    final segmented = SegmentedButton<String>(
      showSelectedIcon: false,
      expandedInsets: narrow ? EdgeInsets.zero : null,
      segments: const [
        ButtonSegment(value: 'week', label: Text('Semaine')),
        ButtonSegment(value: 'month', label: Text('Mois')),
        ButtonSegment(value: 'agenda', label: Text('Agenda')),
      ],
      selected: {view},
      onSelectionChanged: (s) => setState(() => view = s.first),
    );

    Widget body;
    if (narrow && sideOpen) {
      // Petit écran : le panneau (mini-calendrier, agendas, Google) prend tout l'écran
      body = Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 16, 6),
          child: Row(children: [toggle, Text('Agendas', style: titleStyle)]),
        ),
        const Divider(height: 1),
        Expanded(child: Material(color: cs.surface, child: _side(cs))),
      ]);
    } else {
      final header = narrow
          ? Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
        child: Column(children: [
          Row(children: [
            toggle,
            Expanded(child: Text(_title, style: titleStyle, maxLines: 1, overflow: TextOverflow.ellipsis)),
            IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => _shift(-1)),
            IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => _shift(1)),
            IconButton(tooltip: 'Aujourd’hui', icon: const Icon(Icons.today), onPressed: () => _goto(DateTime.now())),
          ]),
          Padding(padding: const EdgeInsets.fromLTRB(8, 0, 0, 0), child: segmented),
        ]),
      )
          : Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 16, 10),
        child: Row(children: [
          toggle,
          const SizedBox(width: 4),
          Text(_title, style: titleStyle),
          const Spacer(),
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => _shift(-1)),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => _shift(1)),
          const SizedBox(width: 8),
          segmented,
          const SizedBox(width: 8),
          OutlinedButton(onPressed: () => _goto(DateTime.now()), child: const Text('Aujourd’hui')),
        ]),
      );

      final content = Column(children: [
        header,
        const Divider(height: 1),
        Expanded(child: view == 'week' ? _week(cs) : view == 'month' ? _month(cs) : _agenda(cs)),
      ]);

      body = Row(children: [
        if (sideOpen && !narrow) ...[
          SizedBox(
            width: sideW.clamp(220.0, maxSide),
            child: Material(color: cs.surface, child: _side(cs)),
          ),
          _resizer(cs, maxSide),
        ],
        Expanded(child: content),
      ]);
    }

    return PopScope(
      canPop: !(widget.active && narrow && sideOpen),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && widget.active) setState(() => sideOpen = false);
      },
      child: body,
    );
  }
}
