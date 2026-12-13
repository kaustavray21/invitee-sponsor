import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 700;

final dateFmt = DateFormat('EEE, d MMM y · h:mm a');
final timeFmt = DateFormat('h:mm a');

/// Subscribes to a stream once per [id], so parent rebuilds don't resubscribe.
class StreamView<T> extends StatefulWidget {
  final String id;
  final Stream<T> Function() stream;
  final Widget Function(BuildContext context, T data) builder;
  const StreamView({super.key, required this.id, required this.stream, required this.builder});

  @override
  State<StreamView<T>> createState() => _StreamViewState<T>();
}

class _StreamViewState<T> extends State<StreamView<T>> {
  late Stream<T> _stream = widget.stream();

  @override
  void didUpdateWidget(covariant StreamView<T> old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) _stream = widget.stream();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
    stream: _stream,
    builder: (context, s) {
      if (s.hasError) return ErrorBox(s.error!);
      if (!s.hasData) {
        return const Center(
          child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
        );
      }
      return widget.builder(context, s.data as T);
    },
  );
}

class ErrorBox extends StatelessWidget {
  final Object error;
  const ErrorBox(this.error, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Text('Something went wrong: $error', style: TextStyle(color: Theme.of(context).colorScheme.error)),
  );
}

String errorText(Object e) => e is FirebaseException ? (e.message ?? e.code) : e.toString();

void showSnack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

final signOutButton = IconButton(
  tooltip: 'Sign out',
  icon: const Icon(Icons.logout),
  onPressed: () => FirebaseAuth.instance.signOut(),
);

/// Centers content and caps its width, for tablets and the web.
class Constrained extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const Constrained({super.key, required this.child, this.maxWidth = 900});

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

class SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;
  const SectionCard({super.key, required this.title, required this.icon, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(vertical: 8),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    ),
  );
}

class FundingCard extends StatelessWidget {
  final Wedding wedding;
  const FundingCard(this.wedding, {super.key});

  @override
  Widget build(BuildContext context) {
    final w = wedding;
    final t = Theme.of(context).textTheme;
    return SectionCard(
      title: 'Honeymoon: ${w.destination}',
      icon: Icons.flight_takeoff,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${money(w.funded)} of ${money(w.goalAmount)}', style: t.headlineSmall),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(value: w.progress, minHeight: 12),
          ),
          const SizedBox(height: 8),
          Text(
            '${(w.progress * 100).toStringAsFixed(0)}% funded · ${w.sponsorsCount} '
            '${w.sponsorsCount == 1 ? 'sponsor' : 'sponsors'} · minimum ${money(w.minSponsorAmount)} per guest',
          ),
        ],
      ),
    );
  }
}

class HeadCountCard extends StatelessWidget {
  final List<Guest> guests;
  const HeadCountCard(this.guests, {super.key});

  @override
  Widget build(BuildContext context) {
    final expected = guests.fold<int>(0, (s, g) => s + g.partySize);
    final inGuests = guests.where((g) => g.checkedIn).toList();
    final arrived = inGuests.fold<int>(0, (s, g) => s + g.partySize);
    return SectionCard(
      title: 'Head count at the gate',
      icon: Icons.groups,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$arrived of $expected people', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(value: expected == 0 ? 0 : arrived / expected, minHeight: 12),
          ),
          const SizedBox(height: 8),
          Text('${inGuests.length} of ${guests.length} invited guests checked in'),
        ],
      ),
    );
  }
}

class ProgramView extends StatelessWidget {
  final List<ProgramItem> items;
  const ProgramView(this.items, {super.key});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const Text('The program hasn\'t been published yet.');
    return Column(
      children: [
        for (final p in items)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: SizedBox(
              width: 64,
              child: Text(p.time, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            title: Text(p.title),
          ),
      ],
    );
  }
}

class MenuView extends StatelessWidget {
  final List<MenuSection> items;
  const MenuView(this.items, {super.key});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const Text('The menu hasn\'t been published yet.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final m in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.course, style: Theme.of(context).textTheme.titleSmall),
                Text(m.items),
              ],
            ),
          ),
      ],
    );
  }
}
