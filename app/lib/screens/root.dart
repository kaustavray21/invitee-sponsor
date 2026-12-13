import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../main.dart' show useEmulator;
import '../models.dart';
import '../repo.dart';
import 'admin_home.dart';
import 'common.dart';
import 'couple_home.dart';
import 'guest_home.dart';

/// Signed out → AuthScreen. Signed in without a profile → ProfileSetup.
/// Otherwise route by role.
class Root extends StatelessWidget {
  const Root({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    builder: (context, s) {
      if (s.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final user = s.data;
      if (user == null) return const AuthScreen();
      return Scaffold(
        body: StreamView<AppUser?>(
          id: user.uid,
          stream: () => Repo.user(user.uid),
          builder: (context, profile) {
            if (profile == null) return ProfileSetupScreen(user: user);
            return switch (profile.role) {
              'admin' => AdminHome(me: profile),
              'couple' => CoupleHome(me: profile),
              _ => GuestHome(me: profile),
            };
          },
        ),
      );
    },
  );
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _create = false, _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final auth = FirebaseAuth.instance;
      final email = normEmail(_email.text);
      if (_create) {
        await auth.createUserWithEmailAndPassword(email: email, password: _password.text);
      } else {
        await auth.signInWithEmailAndPassword(email: email, password: _password.text);
      }
    } catch (e) {
      setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Constrained(
          maxWidth: 440,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 32),
              Icon(Icons.favorite, size: 56, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 12),
              Text('Invitee Sponsor', style: t.headlineMedium, textAlign: TextAlign.center),
              Text(
                'Wedding guests, gate check-in and the honeymoon fund',
                textAlign: TextAlign.center,
                style: t.bodyMedium,
              ),
              const SizedBox(height: 32),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
                onSubmitted: (_) => _submit(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
              const SizedBox(height: 20),
              FilledButton(onPressed: _busy ? null : _submit, child: Text(_create ? 'Create account' : 'Sign in')),
              TextButton(
                onPressed: () => setState(() => _create = !_create),
                child: Text(_create ? 'I already have an account' : 'New here? Create an account'),
              ),
              if (useEmulator) ...[
                const Divider(height: 32),
                Text('Demo accounts (password: password123)', style: t.labelLarge),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in const [
                      'admin@demo.test',
                      'priya@demo.test',
                      'ravi@demo.test',
                      'meera@demo.test',
                      'sam@demo.test',
                    ])
                      ActionChip(
                        label: Text(e),
                        onPressed: () => setState(() {
                          _create = false;
                          _email.text = e;
                          _password.text = 'password123';
                        }),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileSetupScreen extends StatefulWidget {
  final User user;
  const ProfileSetupScreen({super.key, required this.user});
  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _name = TextEditingController();
  String _role = 'guest';
  bool _busy = false;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return showSnack(context, 'Please enter your name');
    setState(() => _busy = true);
    try {
      await Repo.createProfile(widget.user.uid, _name.text.trim(), widget.user.email ?? '', _role);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Set up your profile'), actions: [signOutButton]),
    body: Constrained(
      maxWidth: 480,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Signed in as ${widget.user.email}'),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Your name'),
          ),
          const SizedBox(height: 20),
          const Text('I am…'),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'couple', icon: Icon(Icons.favorite), label: Text('Bride / Groom')),
              ButtonSegment(value: 'guest', icon: Icon(Icons.person), label: Text('Guest')),
            ],
            selected: {_role},
            onSelectionChanged: (s) => setState(() => _role = s.first),
          ),
          const SizedBox(height: 8),
          Text(
            _role == 'guest'
                ? 'The couple must add this email to their guest list before you can see their wedding.'
                : 'You\'ll set up the wedding and honeymoon fund next.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Continue')),
        ],
      ),
    ),
  );
}
