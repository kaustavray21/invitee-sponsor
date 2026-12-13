import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models.dart';
import '../repo.dart';
import 'common.dart';
import 'wedding_form.dart';

class CoupleHome extends StatelessWidget {
  final AppUser me;
  const CoupleHome({super.key, required this.me});

  @override
  Widget build(BuildContext context) => StreamView<List<Wedding>>(
    id: me.email,
    stream: () => Repo.coupleWeddings(me.email),
    builder: (context, weddings) {
      if (weddings.isEmpty) {
        return Scaffold(
          appBar: AppBar(title: Text('Welcome, ${me.name}'), actions: [signOutButton]),
          body: WeddingForm(myEmail: me.email),
        );
      }
      return WeddingManager(weddingId: weddings.first.id, me: me);
    },
  );
}

/// The couple's 4 sections. Admins open the same screen from their list.
class WeddingManager extends StatefulWidget {
  final String weddingId;
  final AppUser me;
  const WeddingManager({super.key, required this.weddingId, required this.me});

  @override
  State<WeddingManager> createState() => _WeddingManagerState();
}

class _WeddingManagerState extends State<WeddingManager> {
  int _tab = 0;

  static const _dests = [
    (Icons.dashboard_outlined, Icons.dashboard, 'Dashboard'),
    (Icons.people_outline, Icons.people, 'Guests'),
    (Icons.event_note_outlined, Icons.event_note, 'Program & menu'),
    (Icons.qr_code_2_outlined, Icons.qr_code_2, 'Gate QR'),
  ];

  @override
  Widget build(BuildContext context) => StreamView<Wedding>(
    id: widget.weddingId,
    stream: () => Repo.wedding(widget.weddingId),
    builder: (context, w) {
      final wide = isWide(context);
      final body = switch (_tab) {
        0 => _Dashboard(w),
        1 => _GuestsTab(w),
        2 => _EventTab(w),
        _ => _GateTab(w),
      };
      return Scaffold(
        appBar: AppBar(
          title: Text(w.title),
          actions: [
            IconButton(
              tooltip: 'Edit wedding',
              icon: const Icon(Icons.edit),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (ctx) => Scaffold(
                    appBar: AppBar(title: const Text('Edit wedding')),
                    body: WeddingForm(myEmail: widget.me.email, wedding: w, onSaved: () => Navigator.of(ctx).pop()),
                  ),
                ),
              ),
            ),
            if (widget.me.role != 'admin') signOutButton,
          ],
        ),
        body: wide
            ? Row(
                children: [
                  NavigationRail(
                    selectedIndex: _tab,
                    labelType: NavigationRailLabelType.all,
                    onDestinationSelected: (i) => setState(() => _tab = i),
                    destinations: [
                      for (final d in _dests)
                        NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3)),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: body),
                ],
              )
            : body,
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: (i) => setState(() => _tab = i),
                destinations: [
                  for (final d in _dests)
                    NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
                ],
              ),
      );
    },
  );
}

// ---------------- Dashboard ----------------

class _Dashboard extends StatelessWidget {
  final Wedding w;
  const _Dashboard(this.w);

  @override
  Widget build(BuildContext context) => StreamView<List<Guest>>(
    id: w.id,
    stream: () => Repo.guests(w.id),
    builder: (context, guests) => StreamView<List<Sponsorship>>(
      id: w.id,
      stream: () => Repo.sponsorships(w.id),
      builder: (context, sponsors) {
        final top = isWide(context)
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: FundingCard(w)),
                  const SizedBox(width: 12),
                  Expanded(child: HeadCountCard(guests)),
                ],
              )
            : Column(children: [FundingCard(w), HeadCountCard(guests)]);
        return Constrained(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (w.weddingDate != null || w.venue.isNotEmpty)
                Text(
                  [
                    if (w.weddingDate != null) dateFmt.format(w.weddingDate!),
                    if (w.venue.isNotEmpty) w.venue,
                  ].join(' · '),
                ),
              const SizedBox(height: 8),
              top,
              SectionCard(
                title: 'Who sponsored what',
                icon: Icons.volunteer_activism,
                child: sponsors.isEmpty
                    ? const Text('No sponsorships yet. Share the app with your guests!')
                    : Column(
                        children: [
                          for (final s in sponsors)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(child: Text(s.guestName.isEmpty ? '?' : s.guestName[0])),
                              title: Text(s.guestName),
                              subtitle: Text(
                                [
                                  if (s.message.isNotEmpty) '"${s.message}"',
                                  if (s.createdAt != null) dateFmt.format(s.createdAt!),
                                  'dummy payment',
                                ].join(' · '),
                              ),
                              trailing: Text(money(s.amount), style: Theme.of(context).textTheme.titleMedium),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

// ---------------- Guests ----------------

class _GuestsTab extends StatelessWidget {
  final Wedding w;
  const _GuestsTab(this.w);

  @override
  Widget build(BuildContext context) => StreamView<List<Guest>>(
    id: w.id,
    stream: () => Repo.guests(w.id),
    builder: (context, guests) {
      final people = guests.fold<int>(0, (s, g) => s + g.partySize);
      return Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => showDialog(
            context: context,
            builder: (_) => GuestDialog(wedding: w),
          ),
          icon: const Icon(Icons.person_add),
          label: const Text('Add guest'),
        ),
        body: Constrained(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Text(
                '${guests.length} invited guests · $people people expected',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              const Text('Guests sign in with the email you enter here.'),
              const SizedBox(height: 12),
              if (guests.isEmpty) const Text('No guests yet. Tap "Add guest".'),
              for (final g in guests)
                Card(
                  child: ListTile(
                    onTap: () => showDialog(
                      context: context,
                      builder: (_) => GuestDialog(wedding: w, guest: g),
                    ),
                    leading: CircleAvatar(child: Text('${g.partySize}')),
                    title: Text(g.label),
                    subtitle: Text([g.email, if (g.phone.isNotEmpty) g.phone].join(' · ')),
                    trailing: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(money(g.sponsoredTotal)),
                        GuestStatusChip(guest: g, wedding: w),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class GuestDialog extends StatefulWidget {
  final Wedding wedding;
  final Guest? guest;
  const GuestDialog({super.key, required this.wedding, this.guest});

  @override
  State<GuestDialog> createState() => _GuestDialogState();
}

class _GuestDialogState extends State<GuestDialog> {
  late final _name = TextEditingController(text: widget.guest?.name);
  late final _email = TextEditingController(text: widget.guest?.email);
  late final _phone = TextEditingController(text: widget.guest?.phone);
  late int _family = widget.guest?.familyCount ?? 0;
  bool _busy = false;

  bool get _isNew => widget.guest == null;

  Future<void> _save() async {
    final email = normEmail(_email.text);
    if (_name.text.trim().isEmpty || !email.contains('@')) {
      return showSnack(context, 'Enter a name and a valid email');
    }
    setState(() => _busy = true);
    try {
      await Repo.saveGuest(
        widget.wedding.id,
        email: email,
        name: _name.text,
        phone: _phone.text,
        familyCount: _family,
        isNew: _isNew,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
      setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${widget.guest!.name}?'),
        content: const Text('Their sponsorships stay on record.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    await Repo.deleteGuest(widget.wedding.id, widget.guest!.email);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(_isNew ? 'Add guest' : 'Edit guest'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Name'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _email,
            enabled: _isNew,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email (they sign in with this)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Phone (optional)'),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(child: Text('Family members coming with them')),
              IconButton.outlined(
                onPressed: _family == 0 ? null : () => setState(() => _family--),
                icon: const Icon(Icons.remove),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text('$_family', style: Theme.of(context).textTheme.titleLarge),
              ),
              IconButton.outlined(
                onPressed: _family >= 20 ? null : () => setState(() => _family++),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Shows as "${_name.text.isEmpty ? 'Guest' : _name.text.trim()}'
              '${_family > 0 ? ' + $_family' : ''}", party of ${_family + 1}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    ),
    actions: [
      if (!_isNew) TextButton(onPressed: _busy ? null : _delete, child: const Text('Remove')),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _busy ? null : _save, child: const Text('Save')),
    ],
  );
}

// ---------------- Program & menu ----------------

class _EventTab extends StatelessWidget {
  final Wedding w;
  const _EventTab(this.w);

  Future<List<String>?> _ask(BuildContext context, String title, List<String> labels) {
    final ctrls = [for (final _ in labels) TextEditingController()];
    return showDialog<List<String>>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < labels.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: ctrls[i],
                    decoration: InputDecoration(labelText: labels[i]),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(c, [for (final t in ctrls) t.text.trim()]),
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final program = SectionCard(
      title: 'Program',
      icon: Icons.schedule,
      trailing: IconButton(
        tooltip: 'Add to program',
        icon: const Icon(Icons.add),
        onPressed: () async {
          final r = await _ask(context, 'Add to program', ['Time (e.g. 18:00)', 'What happens']);
          if (r == null || r[1].isEmpty) return;
          final list = [...w.program, ProgramItem(r[0], r[1])]..sort((a, b) => a.time.compareTo(b.time));
          await Repo.setProgram(w.id, list);
        },
      ),
      child: w.program.isEmpty
          ? const Text('Nothing yet. Guests see this once they have sponsored the minimum.')
          : Column(
              children: [
                for (var i = 0; i < w.program.length; i++)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: SizedBox(width: 64, child: Text(w.program[i].time)),
                    title: Text(w.program[i].title),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => Repo.setProgram(w.id, [...w.program]..removeAt(i)),
                    ),
                  ),
              ],
            ),
    );
    final menu = SectionCard(
      title: 'Menu',
      icon: Icons.restaurant_menu,
      trailing: IconButton(
        tooltip: 'Add to menu',
        icon: const Icon(Icons.add),
        onPressed: () async {
          final r = await _ask(context, 'Add to menu', ['Course (e.g. Starters)', 'Dishes']);
          if (r == null || r[0].isEmpty) return;
          await Repo.setMenu(w.id, [...w.menu, MenuSection(r[0], r[1])]);
        },
      ),
      child: w.menu.isEmpty
          ? const Text('Nothing yet.')
          : Column(
              children: [
                for (var i = 0; i < w.menu.length; i++)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(w.menu[i].course),
                    subtitle: Text(w.menu[i].items),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => Repo.setMenu(w.id, [...w.menu]..removeAt(i)),
                    ),
                  ),
              ],
            ),
    );
    return Constrained(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          isWide(context)
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: program),
                    const SizedBox(width: 12),
                    Expanded(child: menu),
                  ],
                )
              : Column(children: [program, menu]),
        ],
      ),
    );
  }
}

// ---------------- Gate QR ----------------

class _GateTab extends StatelessWidget {
  final Wedding w;
  const _GateTab(this.w);

  @override
  Widget build(BuildContext context) => StreamView<String?>(
    id: w.id,
    stream: () => Repo.gateCode(w.id),
    builder: (context, code) {
      final t = Theme.of(context).textTheme;
      if (code == null) {
        return Center(
          child: FilledButton(onPressed: () => Repo.regenerateGateCode(w.id), child: const Text('Create gate code')),
        );
      }
      final qr = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Welcome to the wedding of', style: t.titleMedium),
          Text(w.title, style: t.headlineMedium, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(12),
            child: QrImageView(data: GatePayload(w.id, code).encode(), size: 300),
          ),
          const SizedBox(height: 12),
          Text('Guests: open the app and scan this to check in', style: t.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          SelectableText('Can\'t scan? Code: $code', style: t.bodyLarge),
          const SizedBox(height: 8),
          TextButton.icon(
            icon: const Icon(Icons.refresh),
            label: const Text('Make a new code'),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Make a new gate code?'),
                  content: const Text('The old QR stops working. Guests already checked in stay checked in.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('New code')),
                  ],
                ),
              );
              if (ok == true) await Repo.regenerateGateCode(w.id);
            },
          ),
        ],
      );
      final count = StreamView<List<Guest>>(
        id: w.id,
        stream: () => Repo.guests(w.id),
        builder: (context, guests) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            HeadCountCard(guests),
            SectionCard(
              title: 'Recent arrivals',
              icon: Icons.how_to_reg,
              child: Builder(
                builder: (context) {
                  final arrived = guests.where((g) => g.checkedIn).toList()
                    ..sort((a, b) => (b.checkedInAt ?? DateTime(0)).compareTo(a.checkedInAt ?? DateTime(0)));
                  if (arrived.isEmpty) return const Text('Nobody yet.');
                  return Column(
                    children: [
                      for (final g in arrived.take(8))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(g.label),
                          subtitle: Text('Party of ${g.partySize}'),
                          trailing: Text(g.checkedInAt == null ? '' : timeFmt.format(g.checkedInAt!)),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      );
      return Constrained(
        maxWidth: 1100,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            isWide(context)
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: qr),
                      const SizedBox(width: 16),
                      Expanded(child: count),
                    ],
                  )
                : Column(children: [qr, const SizedBox(height: 16), count]),
          ],
        ),
      );
    },
  );
}

/// Locked (below the minimum) / Unlocked / Checked in.
class GuestStatusChip extends StatelessWidget {
  final Guest guest;
  final Wedding wedding;
  const GuestStatusChip({super.key, required this.guest, required this.wedding});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (label, icon, color) = guest.checkedIn
        ? ('Checked in', Icons.how_to_reg, Colors.green.shade700)
        : guest.unlocked(wedding)
        ? ('Unlocked', Icons.lock_open, cs.primary)
        : ('Locked', Icons.lock, cs.outline);
    return Chip(
      visualDensity: VisualDensity.compact,
      avatar: Icon(icon, size: 16, color: color),
      label: Text(label, style: TextStyle(color: color)),
      side: BorderSide(color: color),
    );
  }
}
