// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

const _hide = {
  'outbox',
  'savedims',
  'quarantaine',
  'notes',
  'draft',
  'drafts',
  'sent',
  'trash',
  '[gmail]',
};

extension _Dossiers on _HomeState {

  Future<void> _folderOp(Acc a, Mailbox? b, String op) async {
    String? n;
    if (op != 'del') {
      n = await _ask(
        op == 'new' ? 'Nom du nouveau dossier' : 'Nouveau nom',
        b?.name ?? '',
      );
      if (n == null || n.isEmpty) return;
    }
    await _run(
          () => imap(a, (c) async {
        if (op == 'new') {
          await c.createMailbox(n!);
        } else if (op == 'ren') {
          await c.renameMailbox(b!, n!);
        } else {
          await c.deleteMailbox(b!);
        }
      }),
    );
    if (op != 'new' && acc == a && box?.path == b!.path) {
      setState(() {
        box = null;
        msgs = [];
        sel = null;
        full = null;
        _marked.clear();
      });
    }
    await _folders(a);
  }

  Future<void> _folders(Acc a) => _run(() async {
    final l = await imapBg(a, (c) async {
      final all = await c.listMailboxes(recursive: true);
      for (final b in all.where(_visible)) {
        try {
          final st = await c.statusMailbox(b, [StatusFlags.unseen]);
          _unseen['${a.email}|${b.path}'] = st.messagesUnseen;
        } catch (_) {}
      }
      return all;
    });
    l.sort((x, y) => (y.isInbox ? 1 : 0) - (x.isInbox ? 1 : 0));
    setState(() => folders[a] = l);
    _saveFolders(a, l);
  });

  Widget _row({
    required IconData icon,
    required String label,
    Color? iconColor,
    bool selected = false,
    bool bold = false,
    int indent = 0,
    int badge = 0,
    Widget? lead,
    Widget? trailing,
    VoidCallback? onTap,
    List<PopupMenuEntry<String>> menu = const [],
    void Function(String)? onMenu,
    void Function(List<MimeMessage>)? onDrop,
  }) {
    final cs = Theme.of(context).colorScheme;
    Future<void> showCtx(Offset p) async {
      final v = await showMenu<String>(
        context: context,
        position: RelativeRect.fromLTRB(p.dx, p.dy, p.dx, p.dy),
        items: menu,
      );
      if (v != null) onMenu?.call(v);
    }

    final row = _CtxArea(
      onMenu: (p) {
        if (menu.isNotEmpty) showCtx(p);
      },
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 32,
          color: selected ? cs.primaryContainer.withOpacity(.6) : null,
          padding: EdgeInsets.only(left: 8.0 + 18 * indent, right: 8),
          child: Row(
            children: [
              if (lead != null) lead,
              Icon(icon, size: 19, color: iconColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: bold || badge > 0 ? FontWeight.w600 : null,
                  ),
                ),
              ),
              if (badge > 0)
                Text(
                  '$badge',
                  style: TextStyle(
                    color: cs.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              if (trailing != null) trailing,
            ],
          ),
        ),
      ),
    );
    if (onDrop == null) return row;
    return DragTarget<List<MimeMessage>>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (d) => onDrop(d.data),
      builder: (ctx, cand, rej) => Container(
        decoration: BoxDecoration(
          color: cand.isNotEmpty ? cs.primary.withOpacity(.14) : null,
          border: cand.isNotEmpty
              ? Border.all(color: cs.primary, width: 1.5)
              : null,
        ),
        child: row,
      ),
    );
  }

  List<Widget> _sidebar(ColorScheme cs) {
    final w = <Widget>[];
    final amber = Colors.amber.shade700;
    Widget chev(bool closed) =>
        Icon(closed ? Icons.chevron_right : Icons.expand_more, size: 18);
    if (accs.isNotEmpty) {
      w.add(
        _row(
          icon: Icons.all_inbox_outlined,
          iconColor: cs.primary,
          label: 'Boîte regroupée',
          bold: true,
          selected: unified,
          badge: unified ? msgs.where((m) => !m.isSeen).length : 0,
          onTap: _openUnified,
        ),
      );
      w.add(const SizedBox(height: 4));
    }
    for (final a in accs) {
      final closed = _fold.contains(a.email);
      w.add(
        _row(
          icon: Icons.account_circle_outlined,
          iconColor: Colors.teal,
          label: a.email,
          bold: true,
          lead: chev(closed),
          onTap: () => setState(
                () => closed ? _fold.remove(a.email) : _fold.add(a.email),
          ),
          menu: const [
            PopupMenuItem(value: 'new', child: Text('Nouveau dossier')),
            PopupMenuItem(value: 'ref', child: Text('Actualiser')),
          ],
          onMenu: (v) => v == 'new' ? _folderOp(a, null, 'new') : _folders(a),
        ),
      );
      if (!closed) {
        for (final b in _sorted(a)) {
          final sp =
              b.isInbox || b.isSent || b.isDrafts || b.isTrash || b.isJunk;
          w.add(
            _row(
              icon: b.isInbox
                  ? Icons.inbox_outlined
                  : b.isSent
                  ? Icons.send_outlined
                  : b.isDrafts
                  ? Icons.edit_note
                  : b.isTrash
                  ? Icons.delete_outline
                  : b.isJunk
                  ? Icons.report_outlined
                  : Icons.folder_outlined,
              iconColor: sp ? cs.onSurfaceVariant : amber,
              label: b.name,
              indent: 1,
              selected: b.path == box?.path && a == acc,
              badge: _un(a, b),
              onTap: () => _open(a, b),
              menu: const [
                PopupMenuItem(value: 'ren', child: Text('Renommer')),
                PopupMenuItem(value: 'del', child: Text('Supprimer')),
              ],
              onMenu: (v) => _folderOp(a, b, v),
              onDrop: (ms) => _dropServerMany(ms, a, b),
            ),
          );
        }
      }
    }
    w.add(const Divider(height: 16));
    final lc = _fold.contains('*local');
    w.add(
      _row(
        icon: Icons.folder_special_outlined,
        iconColor: Colors.teal,
        label: 'Dossiers locaux',
        bold: true,
        lead: chev(lc),
        onTap: () =>
            setState(() => lc ? _fold.remove('*local') : _fold.add('*local')),
        menu: const [
          PopupMenuItem(value: 'new', child: Text('Nouveau dossier')),
        ],
        onMenu: (v) => _localOp(Directory(_rootPath), 'new'),
        onDrop: (ms) => _dropLocalMany(ms, Directory(_rootPath)),
        trailing: IconButton(
          tooltip: 'Nouveau dossier local',
          iconSize: 16,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 26, height: 26),
          icon: const Icon(Icons.add),
          onPressed: () => _localOp(Directory(_rootPath), 'new'),
        ),
      ),
    );
    if (!lc && lroot != null) w.addAll(_localTiles(lroot!, 1));
    w.add(const Divider(height: 16));
    w.add(_row(icon: Icons.add, label: 'Ajouter un compte', onTap: _addAcc));
    w.add(
      _row(
        icon: allFolders
            ? Icons.visibility_off_outlined
            : Icons.visibility_outlined,
        label: allFolders
            ? 'Masquer les dossiers inutiles'
            : 'Afficher tous les dossiers',
        onTap: () => setState(() => allFolders = !allFolders),
      ),
    );
    return w;
  }

  List<Mailbox> _sorted(Acc a) {
    final l = (folders[a] ?? <Mailbox>[]).where(_visible).toList();
    int r(Mailbox b) => b.isInbox
        ? 0
        : b.isDrafts
        ? 1
        : b.isSent
        ? 2
        : b.isTrash
        ? 3
        : b.isJunk
        ? 4
        : 5;
    l.sort(
          (x, y) => r(x) != r(y)
          ? r(x) - r(y)
          : x.name.toLowerCase().compareTo(y.name.toLowerCase()),
    );
    return l;
  }

  int _un(Acc a, Mailbox b) => _unseen['${a.email}|${b.path}'] ?? 0;

  bool _visible(Mailbox b) =>
      allFolders ||
          b.isInbox ||
          b.isSent ||
          b.isDrafts ||
          b.isTrash ||
          b.isJunk ||
          !_hide.contains(b.name.toLowerCase());
}
