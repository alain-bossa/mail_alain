// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

class _ComposeApp extends StatefulWidget {
  final String payloadPath;
  const _ComposeApp({required this.payloadPath});

  @override
  State<_ComposeApp> createState() => _ComposeAppState();
}

class _ComposeAppState extends State<_ComposeApp> {
  Map<String, dynamic>? _data;
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final raw = await File(widget.payloadPath).readAsString();
      if (!mounted) return;
      setState(() => _data = jsonDecode(raw) as Map<String, dynamic>);
    } catch (e) {
      if (!mounted) return;
      setState(() => _err = '$e');
    }
  }

  Future<void> _finish(String? status) async {
    try {
      final resFile = File('${widget.payloadPath}.result');
      await resFile.writeAsString(status ?? 'cancelled');
    } catch (_) {}
    exit(0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFF1B63D6),
      visualDensity: VisualDensity.compact,
    );
    final dark = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorSchemeSeed: const Color(0xFF1B63D6),
      visualDensity: VisualDensity.compact,
    );

    Widget body;
    if (_err != null) {
      body = Scaffold(body: Center(child: Text('Erreur : $_err')));
    } else if (_data == null) {
      body = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else {
      final accs = ((_data!['accs'] as List?) ?? [])
          .map((e) => Acc.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (accs.isEmpty) {
        body = const Scaffold(
          body: Center(child: Text('Aucun compte configuré.')),
        );
      } else {
        final fromEmail = _data!['fromEmail'] as String? ?? accs.first.email;
        final activeAcc = accs.firstWhere(
              (a) => a.email == fromEmail,
          orElse: () => accs.first,
        );
        final contacts = ((_data!['contacts'] as List?) ?? [])
            .map((e) {
          final m = Map<String, dynamic>.from(e as Map);
          return Contact(
            (m['id'] ?? '').toString(),
            name: (m['name'] ?? '').toString(),
            email: (m['email'] ?? '').toString(),
          );
        })
            .toList();
        final atts = ((_data!['atts'] as List?) ?? [])
            .map((e) {
          final m = Map<String, dynamic>.from(e as Map);
          return Att(
            (m['name'] ?? '').toString(),
            (m['path'] ?? '').toString(),
          );
        })
            .toList();

        body = Scaffold(
          body: Compose(
            accs: accs,
            acc: activeAcc,
            to: (_data!['to'] ?? '').toString(),
            cc: (_data!['cc'] ?? '').toString(),
            subject: (_data!['subject'] ?? '').toString(),
            body: (_data!['body'] ?? '').toString(),
            initialDelta: _data!['delta'] as List?,
            contacts: contacts,
            quoteHtml: _data!['quoteHtml'] as String?,
            quotePlain: _data!['quotePlain'] as String?,
            initialAtts: atts,
            lists: ((_data!['lists'] as List?) ?? [])
                .map((e) => ContactList.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList(),
            signatures: ((_data!['sigs'] as List?) ?? [])
                .map((e) => Sig.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList(),
            onFinished: (res) => unawaited(_finish(res)),
          ),
        );
      }
    }

    return MaterialApp(
      title: 'Rédaction — Courrier',
      localizationsDelegates: FlutterQuillLocalizations.localizationsDelegates,
      supportedLocales: FlutterQuillLocalizations.supportedLocales,
      debugShowCheckedModeBanner: false,
      theme: theme,
      darkTheme: dark,
      home: body,
    );
  }
}

extension _Rediger on _HomeState {

  Future<void> _launchDetachedCompose(
      Map<String, dynamic> payload, {
        bool fromDraft = false,
        MimeMessage? draftMsg,
      }) async {
    Directory? dir;
    try {
      dir = await Directory.systemTemp.createTemp('clairmail_compose_');
      final payloadFile = File(
        '${dir.path}${Platform.pathSeparator}compose.json',
      );
      final resultFile = File('${payloadFile.path}.result');
      await payloadFile.writeAsString(jsonEncode(payload), flush: true);

      await Process.start(
        Platform.resolvedExecutable,
        const [],
        mode: ProcessStartMode.detached,
        environment: {
          ...Platform.environment,
          'COURRIER_COMPOSE_PAYLOAD': payloadFile.path,
        },
        includeParentEnvironment: false,
      );

      final resultDir = dir;
      unawaited(() async {
        try {
          for (var i = 0; i < 60 * 60 * 4; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 500));
            if (await resultFile.exists()) break;
          }
          if (!await resultFile.exists()) return;
          final res = (await resultFile.readAsString()).trim();
          if (!mounted) return;
          if (res == 'sent' || res == 'draft' || res == 'sched') {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  res == 'sent'
                      ? 'Message envoyé'
                      : res == 'sched'
                      ? 'Envoi planifié'
                      : 'Brouillon enregistré',
                ),
              ),
            );
            if (fromDraft && draftMsg != null) {
              sel = draftMsg;
              await _delete();
            }
            if (mounted) await _sync();
          }
        } finally {
          try {
            await resultDir.delete(recursive: true);
          } catch (_) {}
        }
      }());
    } catch (e) {
      if (dir != null) {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Impossible de détacher la fenêtre : $e')),
        );
      }
    }
  }

  Future<void> _compose({
    String to = '',
    String cc = '',
    String subj = '',
    String body = '',
    bool fromDraft = false,
    String? quoteHtml,
    String? quotePlain,
    List<Att> atts = const [],
  }) async {
    if (accs.isEmpty) {
      await _addAcc();
      return;
    }
    final targetAcc = (sel != null ? _accOf(sel!) : null) ?? acc ?? accs.first;
    final draftMsg = fromDraft ? sel : null;
    final offsetIndex = (_draftWindows.length % 8) * 28.0;

    late OverlayEntry entry;
    void removeEntry() {
      if (_draftWindows.remove(entry)) {
        entry.remove();
      }
    }

    entry = OverlayEntry(
      builder: (_) => _FloatingCompose(
        initialOffset: Offset(120 + offsetIndex, 60 + offsetIndex),
        onClose: (_) => removeEntry(),
        child: Compose(
          accs: accs,
          acc: targetAcc,
          to: to,
          cc: cc,
          subject: subj,
          body: body,
          contacts: contacts,
          quoteHtml: quoteHtml,
          quotePlain: quotePlain,
          initialAtts: atts,
          signatures: sigs,
          lists: lists,
          onDetach: (Platform.isAndroid || Platform.isIOS)
              ? null
              : (payload) {
            removeEntry();
            unawaited(
              _launchDetachedCompose(
                payload,
                fromDraft: fromDraft,
                draftMsg: draftMsg,
              ),
            );
          },
          onFinished: (res) async {
            removeEntry();
            if (res == null || res == 'detached' || !mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  res == 'sent'
                      ? 'Message envoyé'
                      : res == 'sched'
                      ? 'Envoi planifié (l’application doit rester ouverte)'
                      : 'Brouillon enregistré',
                ),
              ),
            );
            if (fromDraft && draftMsg != null) {
              sel = draftMsg;
              await _delete();
            }
            if (mounted) await _sync();
          },
        ),
      ),
    );
    _draftWindows.add(entry);
    Overlay.of(context).insert(entry);
  }

  Future<void> _forward() async {
    final m = full!;
    final atts = await _fwdAtts(m);
    final t = _subj(m) ?? '';
    await _compose(
      subj: t.startsWith('Tr :') ? t : 'Tr : $t',
      quoteHtml: forwardQuoteHtml(m),
      quotePlain: forwardQuotePlain(m),
      atts: atts,
    );
  }

  Future<List<Att>> _fwdAtts(MimeMessage m) async {
    final out = <Att>[];
    try {
      for (final i in m.findContentInfo()) {
        if (i.contentDisposition?.disposition != ContentDisposition.attachment) {
          continue;
        }
        final data = m.getPart(i.fetchId)?.decodeContentBinary();
        if (data == null) continue;
        final name = _safe(i.fileName ?? 'piece-jointe');
        final dir = await Directory.systemTemp.createTemp('courrier_');
        final f = File('${dir.path}${Platform.pathSeparator}$name');
        await f.writeAsBytes(data);
        out.add(Att(name, f.path));
      }
    } catch (_) {}
    return out;
  }

  Future<void> _reply(bool all) async {
    final m = full!;
    final own = _accOf(sel!).email;
    final cc = all
        ? [...?m.to, ...?m.cc].map((a) => a.email).where((e) => e != own).join(', ')
        : '';
    final s = _subj(m) ?? '';
    await _compose(
      to: (m.from ?? []).map((a) => a.email).join(', '),
      cc: cc,
      subj: s.startsWith('Re :') ? s : 'Re : $s',
      quoteHtml: replyQuoteHtml(m),
      quotePlain: replyQuotePlain(m),
    );
  }
}
