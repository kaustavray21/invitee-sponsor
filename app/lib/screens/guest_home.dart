import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../models.dart';
import '../repo.dart';
import 'common.dart';

class GuestHome extends StatelessWidget {
  final AppUser me;
  const GuestHome({super.key, required this.me});

  @override
  Widget build(BuildContext context) => StreamView<List<String>>(
    id: me.email,
    stream: () => Repo.guestWeddingIds(me.email),
    builder: (context, ids) {
      if (ids.length == 1) return GuestWeddingScreen(weddingId: ids.first, me: me, showSignOut: true);
      return Scaffold(
        appBar: AppBar(title: Text('Hi, ${me.name}'), actions: [signOutButton]),
        body: Constrained(
          maxWidth: 600,
          child: ids.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'You\'re not on a guest list yet.\n\nAsk the couple to add ${me.email} to their guest list. '
                    'Their wedding will show up here as soon as they do.',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text('You\'re invited to ${ids.length} weddings', style: Theme.of(context).textTheme.titleMedium),
                    for (final id in ids)
                      StreamView<Wedding>(
                        id: id,
                        stream: () => Repo.wedding(id),
                        builder: (context, w) => Card(
                          child: ListTile(
                            leading: const Icon(Icons.favorite),
                            title: Text('The wedding of ${w.title}'),
                            subtitle: Text(w.venue),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => GuestWeddingScreen(weddingId: id, me: me),
                              ),
                            ),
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

class GuestWeddingScreen extends StatelessWidget {
  final String weddingId;
  final AppUser me;
  final bool showSignOut;
  const GuestWeddingScreen({super.key, required this.weddingId, required this.me, this.showSignOut = false});

  @override
  Widget build(BuildContext context) => StreamView<Wedding>(
    id: weddingId,
    stream: () => Repo.wedding(weddingId),
    builder: (context, w) => Scaffold(
      appBar: AppBar(title: Text(w.title), actions: [if (showSignOut) signOutButton]),
      body: StreamView<Guest?>(
        id: '$weddingId/${me.email}',
        stream: () => Repo.guest(weddingId, me.email),
        builder: (context, g) {
          if (g == null) return const Center(child: Text('You\'re no longer on this guest list.'));
          return _GuestBody(w: w, g: g, me: me);
        },
      ),
    ),
  );
}

class _GuestBody extends StatelessWidget {
  final Wedding w;
  final Guest g;
  final AppUser me;
  const _GuestBody({required this.w, required this.g, required this.me});

  Future<void> _checkIn(BuildContext context) async {
    final payload = await Navigator.of(context)
        .push<GatePayload>(MaterialPageRoute(builder: (_) => ScannerScreen(weddingId: w.id)));
    if (payload == null || !context.mounted) return;
    if (payload.weddingId != w.id) {
      return showSnack(context, 'That QR is for a different wedding.');
    }
    try {
      await Repo.checkIn(w.id, g.email, payload.code);
      if (!context.mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => WelcomeScreen(guest: g, wedding: w, checkedInAt: DateTime.now()),
        ),
      );
    } catch (e) {
      if (context.mounted) {
        showSnack(context, 'Check-in failed. Make sure you scanned the QR at the gate. (${errorText(e)})');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final unlocked = g.unlocked(w);
    final remaining = (w.minSponsorAmount - g.sponsoredTotal).clamp(0, double.infinity);

    final invite = SectionCard(
      title: 'You\'re invited',
      icon: Icons.favorite,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('The wedding of ${w.title}', style: t.headlineSmall),
          if (w.weddingDate != null) Text(dateFmt.format(w.weddingDate!)),
          if (w.venue.isNotEmpty) Text(w.venue),
          const SizedBox(height: 8),
          Text('Your party: ${g.label} (${g.partySize} ${g.partySize == 1 ? 'person' : 'people'})'),
        ],
      ),
    );

    final fund = Column(
      children: [
        FundingCard(w),
        SectionCard(
          title: 'Your gift',
          icon: Icons.volunteer_activism,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('You\'ve sponsored ${money(g.sponsoredTotal)}', style: t.titleLarge),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => SponsorSheet(wedding: w, guest: g),
                ),
                icon: const Icon(Icons.card_giftcard),
                label: const Text('Sponsor the honeymoon'),
              ),
              const SizedBox(height: 8),
              StreamView<List<Sponsorship>>(
                id: '${w.id}/${g.email}',
                stream: () => Repo.mySponsorships(w.id, g.email),
                builder: (context, mine) => Column(
                  children: [
                    for (final s in mine)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.check_circle_outline),
                        title: Text(money(s.amount)),
                        subtitle: Text(
                          [
                            if (s.message.isNotEmpty) '"${s.message}"',
                            if (s.createdAt != null) dateFmt.format(s.createdAt!),
                          ].join(' · '),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final List<Widget> event;
    if (!unlocked) {
      event = [
        SectionCard(
          title: 'Locked',
          icon: Icons.lock,
          child: Text(
            'Sponsor ${money(remaining)} more to unlock gate check-in, the program and the menu. '
            'The minimum is ${money(w.minSponsorAmount)} in total.',
          ),
        ),
      ];
    } else {
      event = [
        SectionCard(
          title: 'Gate check-in',
          icon: Icons.qr_code_scanner,
          child: g.checkedIn
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Checked in${g.checkedInAt == null ? '' : ' at ${timeFmt.format(g.checkedInAt!)}'}. Enjoy the wedding!',
                      style: t.titleMedium?.copyWith(color: Colors.green.shade700),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => WelcomeScreen(guest: g, wedding: w, checkedInAt: g.checkedInAt),
                        ),
                      ),
                      child: const Text('Show my welcome screen'),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('At the entrance, scan the QR shown at the gate. You can\'t enter without checking in.'),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => _checkIn(context),
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('Scan gate QR'),
                    ),
                  ],
                ),
        ),
        SectionCard(title: 'Program', icon: Icons.schedule, child: ProgramView(w.program)),
        SectionCard(title: 'Menu', icon: Icons.restaurant_menu, child: MenuView(w.menu)),
      ];
    }

    return Constrained(
      maxWidth: 1100,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (isWide(context))
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Column(children: [invite, fund])),
                const SizedBox(width: 16),
                Expanded(child: Column(children: event)),
              ],
            )
          else ...[
            invite,
            ...event,
            fund,
          ],
        ],
      ),
    );
  }
}

class SponsorSheet extends StatefulWidget {
  final Wedding wedding;
  final Guest guest;
  const SponsorSheet({super.key, required this.wedding, required this.guest});

  @override
  State<SponsorSheet> createState() => _SponsorSheetState();
}

class _SponsorSheetState extends State<SponsorSheet> {
  late final num _suggested = () {
    final rem = widget.wedding.minSponsorAmount - widget.guest.sponsoredTotal;
    return rem > 0 ? rem : widget.wedding.minSponsorAmount;
  }();
  late final _amount = TextEditingController(text: '$_suggested');
  final _message = TextEditingController();
  bool _busy = false;

  Future<void> _pay() async {
    final amount = num.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) return showSnack(context, 'Enter an amount above 0');
    setState(() => _busy = true);
    try {
      await Repo.sponsorDummy(
        widget.wedding.id,
        email: widget.guest.email,
        guestName: widget.guest.name,
        amount: amount,
        message: _message.text,
      );
      if (!mounted) return;
      Navigator.pop(context);
      showSnack(context, 'Thank you! ${money(amount)} recorded (dummy payment).');
    } catch (e) {
      if (mounted) {
        showSnack(context, errorText(e));
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final chips = {_suggested, 5000, 10000, 25000}.toList()..sort();
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Sponsor ${widget.wedding.title}\'s honeymoon', style: Theme.of(context).textTheme.titleLarge),
              Text('Destination: ${widget.wedding.destination}'),
              const SizedBox(height: 16),
              TextField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ '),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final c in chips)
                    ActionChip(label: Text(money(c)), onPressed: () => setState(() => _amount.text = '$c')),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _message,
                decoration: const InputDecoration(labelText: 'Message for the couple (optional)'),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text('Demo mode: this is a dummy payment. No real money moves.'),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _busy ? null : _pay,
                icon: const Icon(Icons.payments),
                label: const Text('Pay (dummy)'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Camera scanner for the gate QR, with a typed-code fallback.
/// Pops with the scanned [GatePayload].
class ScannerScreen extends StatefulWidget {
  final String weddingId;
  const ScannerScreen({super.key, required this.weddingId});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  final _code = TextEditingController();
  bool _done = false;

  void _finish(GatePayload p) {
    if (_done) return;
    _done = true;
    Navigator.pop(context, p);
  }

  void _onDetect(BarcodeCapture capture) {
    for (final b in capture.barcodes) {
      final p = GatePayload.parse(b.rawValue ?? '');
      if (p != null) return _finish(p);
    }
  }

  void _submitCode() {
    final raw = _code.text.trim();
    if (raw.isEmpty) return;
    _finish(GatePayload.parse(raw) ?? GatePayload(widget.weddingId, raw));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scan the gate QR')),
    body: Column(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              MobileScanner(
                controller: _controller,
                onDetect: _onDetect,
                errorBuilder: (context, error) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Camera unavailable (${error.errorCode.name}). Type the code below instead.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
              Center(
                child: Container(
                  width: 240,
                  height: 240,
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white, width: 3),
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _code,
                    decoration: const InputDecoration(labelText: 'Can\'t scan? Type the gate code'),
                    onSubmitted: (_) => _submitCode(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _submitCode, child: const Text('Check in')),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class WelcomeScreen extends StatelessWidget {
  final Guest guest;
  final Wedding wedding;
  final DateTime? checkedInAt;
  const WelcomeScreen({super.key, required this.guest, required this.wedding, this.checkedInAt});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final on = cs.onPrimary;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [cs.primary, cs.tertiary],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.celebration, size: 96, color: on),
                  const SizedBox(height: 24),
                  Text(
                    'Welcome, ${guest.name}',
                    style: t.displaySmall?.copyWith(color: on),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text('to the wedding of', style: t.titleLarge?.copyWith(color: on)),
                  Text(
                    '${wedding.groomName} & ${wedding.brideName}',
                    style: t.displayMedium?.copyWith(color: on, fontWeight: FontWeight.w600),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  Chip(
                    avatar: const Icon(Icons.groups),
                    label: Text(
                      'Party of ${guest.partySize}'
                      '${checkedInAt == null ? '' : ' · checked in at ${timeFmt.format(checkedInAt!)}'}',
                    ),
                  ),
                  const SizedBox(height: 32),
                  FilledButton.tonal(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('See the program and menu'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
