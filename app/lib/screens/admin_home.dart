import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../repo.dart';
import 'common.dart';
import 'couple_home.dart';

class AdminHome extends StatefulWidget {
  final AppUser me;
  const AdminHome({super.key, required this.me});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Admin'), actions: [signOutButton]),
    body: _tab == 0 ? _Weddings(me: widget.me) : _Users(me: widget.me),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (i) => setState(() => _tab = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.favorite_border), selectedIcon: Icon(Icons.favorite), label: 'Weddings'),
        NavigationDestination(
          icon: Icon(Icons.manage_accounts_outlined),
          selectedIcon: Icon(Icons.manage_accounts),
          label: 'Users',
        ),
      ],
    ),
  );
}

class _Weddings extends StatelessWidget {
  final AppUser me;
  const _Weddings({required this.me});

  @override
  Widget build(BuildContext context) => StreamView<List<Wedding>>(
    id: 'all',
    stream: Repo.allWeddings,
    builder: (context, weddings) => Constrained(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('${weddings.length} weddings', style: Theme.of(context).textTheme.titleMedium),
          for (final w in weddings)
            Card(
              child: InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => WeddingManager(weddingId: w.id, me: me),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(w.title, style: Theme.of(context).textTheme.titleLarge),
                      Text([if (w.weddingDate != null) dateFmt.format(w.weddingDate!), w.venue].join(' · ')),
                      Text('Couple: ${w.coupleEmails.join(', ')}'),
                      const SizedBox(height: 8),
                      Text('${money(w.funded)} of ${money(w.goalAmount)} for ${w.destination}'),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(value: w.progress),
                      const SizedBox(height: 8),
                      StreamView<List<Guest>>(
                        id: w.id,
                        stream: () => Repo.guests(w.id),
                        builder: (context, guests) {
                          final expected = guests.fold<int>(0, (s, g) => s + g.partySize);
                          final arrived = guests.where((g) => g.checkedIn).fold<int>(0, (s, g) => s + g.partySize);
                          return Text('${guests.length} guests · head count $arrived of $expected people');
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Users extends StatelessWidget {
  final AppUser me;
  const _Users({required this.me});

  @override
  Widget build(BuildContext context) => StreamView<List<AppUser>>(
    id: 'users',
    stream: Repo.allUsers,
    builder: (context, users) => Constrained(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('${users.length} users', style: Theme.of(context).textTheme.titleMedium),
          for (final u in users)
            ListTile(
              leading: CircleAvatar(child: Text(u.name.isEmpty ? '?' : u.name[0])),
              title: Text(u.name),
              subtitle: Text(u.email),
              trailing: DropdownButton<String>(
                value: u.role,
                onChanged: u.uid == me.uid
                    ? null
                    : (r) async {
                        if (r == null) return;
                        try {
                          await Repo.setRole(u.uid, r);
                        } catch (e) {
                          if (context.mounted) showSnack(context, errorText(e));
                        }
                      },
                items: const [
                  DropdownMenuItem(value: 'admin', child: Text('Admin')),
                  DropdownMenuItem(value: 'couple', child: Text('Couple')),
                  DropdownMenuItem(value: 'guest', child: Text('Guest')),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
