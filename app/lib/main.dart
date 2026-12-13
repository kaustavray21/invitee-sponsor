import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/root.dart';

/// Talk to the local Firebase Emulator Suite (default) instead of a real project.
const useEmulator = bool.fromEnvironment('USE_EMULATOR', defaultValue: true);

/// Where the emulators are reachable. On Android use `adb reverse` so the
/// device's 127.0.0.1 reaches this machine, or pass this machine's LAN IP.
/// On Android, FlutterFire rewrites both "localhost" and "127.0.0.1" to the
/// AVD-only host 10.0.2.2, which a real device can't reach. "0.0.0.0" is not
/// rewritten and still means the device's own loopback, where `adb reverse`
/// listens.
const _emulatorHostOverride = String.fromEnvironment('EMULATOR_HOST');
String get emulatorHost =>
    _emulatorHostOverride.isNotEmpty ? _emulatorHostOverride : (kIsWeb ? 'localhost' : '0.0.0.0');

/// Placeholder options for the `demo-` project, which needs no real Firebase
/// project. Replace with `DefaultFirebaseOptions.currentPlatform` from
/// `flutterfire configure` when moving to a real project (PLAN.md §6).
FirebaseOptions get demoOptions => FirebaseOptions(
  apiKey: 'demo-api-key',
  appId: kIsWeb ? '1:1234567890:web:0123456789abcdef' : '1:1234567890:android:0123456789abcdef',
  messagingSenderId: '1234567890',
  projectId: 'demo-invitee-sponsor',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: demoOptions);
  if (useEmulator) {
    await FirebaseAuth.instance.useAuthEmulator(emulatorHost, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(emulatorHost, 8080);
  }
  runApp(const InviteeSponsorApp());
}

class InviteeSponsorApp extends StatelessWidget {
  const InviteeSponsorApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF8E2C48);
    return MaterialApp(
      title: 'Invitee Sponsor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
      ),
      home: const Root(),
    );
  }
}
