// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

// ───────────── Rédaction ─────────────
class Compose extends StatefulWidget {
  final List<Acc> accs;
  final Acc acc;
  final String to, cc, subject, body;
  final List? initialDelta;
  final List<Contact> contacts;
  final String? quoteHtml, quotePlain;
  final List<Att> initialAtts;
  final void Function(String?)? onFinished;
  final void Function(Map<String, dynamic>)? onDetach;
  final List<Sig>? signatures;
  final List<ContactList> lists;

  const Compose({
    super.key,
    required this.accs,
    required this.acc,
    this.to = '',
    this.cc = '',
    this.subject = '',
    this.body = '',
    this.initialDelta,
    this.contacts = const [],
    this.quoteHtml,
    this.quotePlain,
    this.initialAtts = const [],
    this.onFinished,
    this.onDetach,
    this.signatures,
    this.lists = const [],
  });

  @override
  State<Compose> createState() => _ComposeState();
}

class _ComposeState extends State<Compose> {
  List<Sig> get _sg => widget.signatures ?? defaultSigs();
  static const emojis = [
    '😀',
    '😁',
    '😂',
    '😊',
    '😉',
    '😍',
    '😎',
    '🤔',
    '😢',
    '👍',
    '👏',
    '🙏',
    '🎉',
    '❤️',
    '🔥',
  ];

  late Acc from;
  late final to = TextEditingController(text: widget.to);
  late final cc = TextEditingController(text: widget.cc);
  final bcc = TextEditingController();
  final fTo = FocusNode(), fCc = FocusNode(), fBcc = FocusNode();
  List<Contact> sugg = [];
  TextEditingController? suggFor;
  late final subj = TextEditingController(text: widget.subject);
  final q = QuillController.basic();
  final atts = <Att>[];
  late bool showCc = widget.cc.isNotEmpty;
  bool showBcc = false, busy = false, _dropping = false;

  String? _quoteHtml;
  String? err, _curSig;
  int sigI = 0;
  final FocusNode _qFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _quoteHtml = widget.quoteHtml;

    // Utilise l'instance du compte présente dans widget.accs lorsque
    // l'adresse correspond, afin que le menu déroulant ait une valeur valide.
    final wantedEmail = widget.acc.email.trim().toLowerCase();
    from = widget.accs.firstWhere(
          (a) => a.email.trim().toLowerCase() == wantedEmail,
      orElse: () => widget.acc,
    );

    if (widget.initialDelta != null && widget.initialDelta!.isNotEmpty) {
      try {
        q.document = Document.fromJson(widget.initialDelta!);
      } catch (_) {
        if (widget.body.isNotEmpty) q.document.insert(0, widget.body);
      }
    } else if (widget.body.isNotEmpty) {
      q.document.insert(0, widget.body);
    }
    atts.addAll(widget.initialAtts);
  }

  @override
  void dispose() {
    _qFocus.dispose();
    q.dispose();
    to.dispose();
    cc.dispose();
    bcc.dispose();
    subj.dispose();
    fTo.dispose();
    fCc.dispose();
    fBcc.dispose();
    super.dispose();
  }

  void _close([String? result]) {
    if (widget.onFinished != null) {
      widget.onFinished!(result);
    } else if (mounted) {
      Navigator.of(context).maybePop(result);
    }
  }

  void _detach() {
    if (widget.onDetach == null) return;
    final payload = <String, dynamic>{
      'accs': [for (final a in widget.accs) a.toJson()],
      'sigs': [for (final x in _sg) x.toJson()],
      'lists': [for (final x in widget.lists) x.toJson()],
      'fromEmail': from.email,
      'to': to.text,
      'cc': cc.text,
      'bcc': bcc.text,
      'subject': subj.text,
      'body': q.document.toPlainText(),
      'delta': q.document.toDelta().toJson(),
      'quoteHtml': _quoteHtml,
      'quotePlain': widget.quotePlain,
      'atts': [
        for (final t in atts) {'name': t.name, 'path': t.path},
      ],
      'contacts': [
        for (final c in widget.contacts)
          {'id': c.id, 'name': c.name, 'email': c.email},
      ],
    };
    widget.onDetach!(payload);
    _close('detached');
  }

  void _restoreEditorFocus() {
    Future<void>.delayed(const Duration(milliseconds: 40), () {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (q.selection.baseOffset < 0) {
          final end = q.document.length - 1;
          if (end >= 0) {
            q.updateSelection(
              TextSelection.collapsed(offset: end),
              ChangeSource.local,
            );
          }
        }
        if (!_qFocus.hasFocus) {
          _qFocus.requestFocus();
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    // Une seule entrée par adresse email (insensible à la casse/aux espaces).
    final accounts = <String, Acc>{};
    for (final account in widget.accs) {
      final key = account.email.trim().toLowerCase();
      accounts.putIfAbsent(key, () => account);
    }
    final selectedEmail = from.email.trim().toLowerCase();
    accounts.putIfAbsent(selectedEmail, () => from);
    Widget row(String label, Widget child, [Widget? trailing]) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: child),
          if (trailing != null) trailing,
        ],
      ),
    );
    Widget field(TextEditingController c, String hint) => TextField(
      controller: c,
      decoration: InputDecoration(
        hintText: hint,
        border: InputBorder.none,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
      ),
    );
    void suggest(TextEditingController c, String text) {
      final tok = text.split(RegExp('[,;]')).last.trim().toLowerCase();
      final l = tok.isEmpty
          ? <Contact>[]
          : widget.contacts
          .where((k) {
        final n = k.name.toLowerCase();
        return n.startsWith(tok) ||
            n.split(RegExp(r'\s+')).any((w) => w.startsWith(tok)) ||
            k.email.toLowerCase().startsWith(tok);
      })
          .take(8)
          .toList();
      final ll = tok.isEmpty
          ? <Contact>[]
          : [
        for (final x in widget.lists)
          if ((x.name.toLowerCase().startsWith(tok) ||
              x.name.toLowerCase().split(RegExp(r'\s+')).any((w) => w.startsWith(tok))) &&
              listAddresses(x, widget.contacts).isNotEmpty)
            Contact(
              'list:${x.id}',
              name: x.name,
              email: 'Liste · ${x.members.length} contact(s)',
              notes: listAddresses(x, widget.contacts),
            ),
      ].take(4).toList();
      setState(() {
        sugg = [...ll, ...l];
        suggFor = c;
      });
    }

    void choose(TextEditingController c, FocusNode f, Contact o) {
      final i = c.text.lastIndexOf(RegExp('[,;]'));
      final pre = i < 0 ? '' : '${c.text.substring(0, i + 1)} ';
      final t = '$pre${o.id.startsWith('list:') ? o.notes : o.display}, ';
      c.value = TextEditingValue(
        text: t,
        selection: TextSelection.collapsed(offset: t.length),
      );
      setState(() => sugg = []);
      f.requestFocus();
    }

    Widget addr(TextEditingController c, FocusNode f, String hint) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: c,
          focusNode: f,
          onChanged: (v) => suggest(c, v),
          onSubmitted: (_) {
            if (suggFor == c && sugg.isNotEmpty) choose(c, f, sugg.first);
          },
          decoration: InputDecoration(
            hintText: hint,
            border: InputBorder.none,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
        if (suggFor == c && sugg.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: cs.surface,
              elevation: 2,
              shape: RoundedRectangleBorder(
                side: BorderSide(color: cs.outlineVariant),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                children: [
                  for (final o in sugg)
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      leading: CircleAvatar(
                        radius: 12,
                        child: o.id.startsWith('list:')
                            ? const Icon(Icons.group, size: 14)
                            : Text(
                          (o.name.isEmpty ? o.email : o.name).isEmpty
                              ? '?'
                              : (o.name.isEmpty ? o.email : o.name)[0]
                              .toUpperCase(),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      title: Text(o.name.isEmpty ? o.email : o.name),
                      subtitle: o.name.isEmpty ? null : Text(o.email),
                      onTap: () => choose(c, f, o),
                    ),
                ],
              ),
            ),
          ),
      ],
    );

    return Material(
      color: cs.surface,
      child: DropTarget(
        onDragEntered: (_) => setState(() => _dropping = true),
        onDragExited: (_) => setState(() => _dropping = false),
        onDragDone: (details) {
          setState(() => _dropping = false);
          final added = details.files
              .where(
                (f) => f.path.isNotEmpty && FileSystemEntity.isFileSync(f.path),
          )
              .map((f) => Att(f.name, f.path))
              .toList();
          if (added.isNotEmpty) {
            setState(() => atts.addAll(added));
          }
        },
        child: Container(
          decoration: BoxDecoration(
            border: _dropping ? Border.all(color: cs.primary, width: 2) : null,
          ),
          child: SizedBox.expand(
            child: Column(
              children: [
                Container(
                  color: cs.surfaceContainerHighest.withOpacity(.5),
                  padding: const EdgeInsets.fromLTRB(20, 10, 8, 10),
                  child: Row(
                    children: [
                      Text(
                        'Nouveau message',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      if (widget.onDetach != null)
                        IconButton(
                          tooltip: 'Détacher dans une fenêtre Windows',
                          icon: const Icon(Icons.open_in_new),
                          onPressed: busy ? null : _detach,
                        ),
                      IconButton(
                        tooltip: 'Fermer',
                        icon: const Icon(Icons.close),
                        onPressed: busy ? null : () => _close(),
                      ),
                    ],
                  ),
                ),
                row(
                  'De',
                  Align(
                    alignment: Alignment.centerLeft,
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: selectedEmail,
                        items: [
                          for (final entry in accounts.entries)
                            DropdownMenuItem<String>(
                              value: entry.key,
                              child: Text(
                                entry.value.email,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                        onChanged: (email) {
                          if (email == null) return;
                          final account = accounts[email];
                          if (account == null) return;
                          setState(() => from = account);
                          if (sigI != 0) _setSig(sigI);
                        },
                      ),
                    ),
                  ),
                  DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: sigI,
                      icon: const Icon(Icons.expand_more, size: 18),
                      items: [
                        for (var i = 0; i < _sg.length + 1; i++)
                          DropdownMenuItem(
                            value: i,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.edit_outlined, size: 16),
                                const SizedBox(width: 6),
                                Text(i == 0 ? 'Aucune signature' : _sg[i - 1].name),
                              ],
                            ),
                          ),
                      ],
                      onChanged: (i) => _setSig(i!),
                    ),
                  ),
                ),
                row(
                  'À',
                  addr(
                    to,
                    fTo,
                    'Tapez un nom ou une adresse · séparer par des virgules',
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () => setState(() => showCc = !showCc),
                        child: const Text('Cc'),
                      ),
                      TextButton(
                        onPressed: () => setState(() => showBcc = !showBcc),
                        child: const Text('Cci'),
                      ),
                    ],
                  ),
                ),
                if (showCc) row('Cc', addr(cc, fCc, 'Copie visible')),
                if (showBcc) row('Cci', addr(bcc, fBcc, 'Copie cachée')),
                row('Objet', field(subj, 'De quoi parle ce message ?')),
                Container(
                  color: cs.surfaceContainerHighest.withOpacity(.35),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Listener(
                          onPointerUp: (_) => _restoreEditorFocus(),
                          child: QuillSimpleToolbar(
                            controller: q,
                            config: QuillSimpleToolbarConfig(
                              multiRowsDisplay:
                              MediaQuery.sizeOf(context).width >= 700,
                            ),
                          ),
                        ),
                      ),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.emoji_emotions_outlined),
                        tooltip: 'Smileys',
                        onSelected: _emoji,
                        itemBuilder: (_) => [
                          for (final e in emojis)
                            PopupMenuItem(
                              value: e,
                              child: Text(e, style: const TextStyle(fontSize: 20)),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: QuillEditor.basic(
                      controller: q,
                      focusNode: _qFocus,
                      config: const QuillEditorConfig(
                        placeholder: 'Écrivez votre message…',
                      ),
                    ),
                  ),
                ),
                if (widget.quoteHtml != null)
                  Container(
                    constraints: const BoxConstraints(maxHeight: 170),
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      border: Border.all(color: cs.outlineVariant),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Message d’origine : il sera envoyé à la suite de votre texte, avec sa mise en forme et ses images.',
                            style: TextStyle(fontSize: 12, color: cs.outline),
                          ),
                          const SizedBox(height: 4),
                          HtmlWidget(
                            _noFixedHeight(
                              widget.quoteHtml!.replaceAll(
                                RegExp(r'data:[^"\s)]+'),
                                '',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (atts.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Wrap(
                        spacing: 6,
                        children: [
                          for (final t in atts)
                            InputChip(
                              avatar: const Icon(Icons.attach_file, size: 16),
                              label: Text(t.name),
                              onDeleted: () => setState(() => atts.remove(t)),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (err != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(err!, style: TextStyle(color: cs.error)),
                    ),
                  ),
                Container(
                  color: cs.surfaceContainerHighest.withOpacity(.5),
                  padding: EdgeInsets.symmetric(
                    horizontal: MediaQuery.sizeOf(context).width < 700 ? 8 : 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      FilledButton.icon(
                        onPressed: busy ? null : () => _go(false),
                        icon: const Icon(Icons.send, size: 18),
                        label: Text(busy ? 'Envoi…' : 'Envoyer'),
                      ),
                      IconButton(
                        tooltip: 'Planifier l’envoi',
                        icon: const Icon(Icons.schedule),
                        onPressed: busy ? null : _schedule,
                      ),
                      if (MediaQuery.sizeOf(context).width < 700)
                        IconButton(
                          tooltip: 'Joindre des fichiers',
                          icon: const Icon(Icons.attach_file),
                          onPressed: _attach,
                        )
                      else
                        TextButton.icon(
                          onPressed: _attach,
                          icon: const Icon(Icons.attach_file),
                          label: const Text('Joindre des fichiers'),
                        ),
                      const Spacer(),
                      if (MediaQuery.sizeOf(context).width < 700)
                        IconButton(
                          tooltip: 'Enregistrer le brouillon',
                          icon: const Icon(Icons.save_outlined),
                          onPressed: busy ? null : () => _go(true),
                        )
                      else
                        OutlinedButton(
                          onPressed: busy ? null : () => _go(true),
                          child: const Text('Enregistrer le brouillon'),
                        ),
                      IconButton(
                        tooltip: 'Abandonner le message',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: busy ? null : () => _close(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _normalizeEmailHtml(List delta, String html) {
    var out = _applyDeltaColorsToHtml(delta, html);
    out = out
        .replaceAll(RegExp(r'\\+2610'), '☐')
        .replaceAll(RegExp(r'\\+2611'), '☑');
    out = out.replaceAllMapped(
      RegExp(r'<pre([^>]*)>', caseSensitive: false),
          (m) =>
      '<pre${m[1]} style="background:#f4f5f7;color:#111827;padding:10px 12px;border-radius:6px;white-space:pre-wrap;">',
    );
    return out;
  }

  String _applyDeltaColorsToHtml(List delta, String html) {
    final spans = <String, String>{};
    for (final op in delta) {
      final insert = op['insert'];
      if (insert is! String) continue;
      final attrs = op['attributes'];
      if (attrs is! Map) continue;
      final color = _cssColor(attrs['color']);
      final bg = _cssColor(attrs['background']);
      if (color.isEmpty && bg.isEmpty) continue;

      final styles = <String>[
        if (color.isNotEmpty) 'color:$color',
        if (bg.isNotEmpty) 'background-color:$bg',
      ];
      final key = _esc(insert).replaceAll('\n', '<br>');
      if (key.trim().isNotEmpty) {
        spans[key] = '<span style="${styles.join(';')}">$key</span>';
      }
    }

    var out = html;
    for (final e in spans.entries) {
      out = out.replaceAllMapped(
        RegExp('(?<!style="[^"]*>)${RegExp.escape(e.key)}'),
            (_) => e.value,
      );
    }
    return out;
  }

  Future<void> _attach() async {
    final r = await FilePicker.pickFiles();
    if (r == null) return;
    setState(
          () => atts.addAll(
        r.files
            .where((f) => f.path != null)
            .map((f) => Att(f.name, f.path!)),
      ),
    );
  }

  Future<MimeMessage> _build() {
    final rawDelta = q.document.toDelta().toJson();
    final delta = rawDelta.map((e) {
      final m = Map<String, dynamic>.from(e as Map);
      final attrs = m['attributes'];
      if (attrs is Map) {
        final fixed = Map<String, dynamic>.from(attrs);
        for (final k in ['color', 'background']) {
          if (fixed.containsKey(k)) fixed[k] = _cssColor(fixed[k]);
        }
        m['attributes'] = fixed;
      }
      return m;
    }).toList();

    var html = QuillDeltaToHtmlConverter(
      delta,
      ConverterOptions.forEmail(),
    ).convert();
    html = _normalizeEmailHtml(delta, html);

    return buildMsg(
      from,
      to: to.text,
      cc: cc.text,
      bcc: bcc.text,
      subject: subj.text,
      html: widget.quoteHtml == null
          ? html
          : '$html<br><br>${widget.quoteHtml}',
      plain: widget.quotePlain == null
          ? q.document.toPlainText()
          : '${q.document.toPlainText()}\n\n${widget.quotePlain}',
      atts: atts,
    );
  }

  String _cssColor(dynamic v) {
    if (v is! String) return '';
    final s = v.trim();
    if (RegExp(r'^#[0-9a-fA-F]{8}$').hasMatch(s)) return '#${s.substring(3)}';
    return s;
  }

  void _emoji(String e) {
    final i = q.selection.baseOffset < 0 ? 0 : q.selection.baseOffset;
    q.replaceText(i, 0, e, TextSelection.collapsed(offset: i + e.length));
  }

  Future<void> _go(bool draft) async {
    setState(() {
      busy = true;
      err = null;
    });
    try {
      final m = await _build();
      if (draft) {
        await saveCopy(from, m, draft: true);
      } else {
        await smtpSend(from, m);
        try {
          await saveCopy(from, m, draft: false);
        } catch (_) {}
      }
      if (mounted) _close(draft ? 'draft' : 'sent');
    } catch (e) {
      setState(() {
        busy = false;
        err = '$e';
      });
    }
  }

  Future<void> _schedule() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: DateTime(now.year + 2),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
    );
    if (t == null) return;
    final at = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    if (!at.isAfter(DateTime.now())) {
      setState(() => err = 'Choisissez une date et une heure dans le futur.');
      return;
    }
    setState(() {
      busy = true;
      err = null;
    });
    try {
      final m = await _build();
      final a = from;
      Timer(at.difference(DateTime.now()), () async {
        try {
          await smtpSend(a, m);
          try {
            await saveCopy(a, m, draft: false);
          } catch (_) {}
        } catch (_) {}
      });
      if (mounted) _close('sched');
    } catch (e) {
      setState(() {
        busy = false;
        err = '$e';
      });
    }
  }

  void _setSig(int i) {
    if (_curSig != null) {
      final k = q.document.toPlainText().lastIndexOf(_curSig!);
      if (k >= 0) q.replaceText(k, _curSig!.length, '', null);
    }
    _curSig = i == 0 ? null : '\n${_sg[i - 1].text.replaceAll('{nom}', from.name)}';
    if (_curSig != null) {
      q.replaceText(q.document.length - 1, 0, _curSig!, null);
    }
    setState(() => sigI = i);
  }
}

class _FloatingCompose extends StatefulWidget {
  final Offset initialOffset;
  final ValueChanged<String?> onClose;
  final Widget child;
  const _FloatingCompose({
    required this.initialOffset,
    required this.onClose,
    required this.child,
  });

  @override
  State<_FloatingCompose> createState() => _FloatingComposeState();
}

class _FloatingComposeState extends State<_FloatingCompose> {
  late Offset _pos = widget.initialOffset;

  /// Navigator propre à la fenêtre : ses menus déroulants, sélecteurs de date
  /// et boîtes de dialogue s'affichent au-dessus d'elle (et non derrière).
  Widget get _body => Navigator(
    onGenerateRoute: (_) =>
        MaterialPageRoute<void>(builder: (_) => widget.child),
  );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (size.width < 700) {
      // Petit écran : la rédaction occupe tout l'écran (au-dessus du clavier)
      return Positioned.fill(
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: _body,
            ),
          ),
        ),
      );
    }
    final w = 880.0.clamp(420.0, size.width - 24);
    final h = 720.0.clamp(380.0, size.height - 24);
    return Positioned(
      left: _pos.dx.clamp(0.0, (size.width - 160).clamp(0.0, size.width)),
      top: _pos.dy.clamp(0.0, (size.height - 60).clamp(0.0, size.height)),
      width: w,
      height: h,
      child: Material(
        elevation: 16,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            GestureDetector(
              onPanUpdate: (d) => setState(() => _pos += d.delta),
              child: MouseRegion(
                cursor: SystemMouseCursors.move,
                child: Container(
                  height: 14,
                  color: Theme.of(context).colorScheme.primary.withOpacity(.18),
                  child: Center(
                    child: Container(
                      width: 48,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.outline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: _body),
          ],
        ),
      ),
    );
  }
}

