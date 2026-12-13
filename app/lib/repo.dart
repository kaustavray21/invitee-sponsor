import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'models.dart';

/// All Firestore reads and writes. Rules in firestore.rules enforce who may
/// do what; these methods just shape the documents.
class Repo {
  Repo._();
  static FirebaseFirestore get db => FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> _wedding(String id) => db.doc('weddings/$id');
  static DocumentReference<Map<String, dynamic>> _guest(String wid, String email) =>
      db.doc('weddings/$wid/guests/${normEmail(email)}');
  static DocumentReference<Map<String, dynamic>> _gate(String wid) => db.doc('weddings/$wid/private/gate');

  static String _newCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789';
    final r = Random.secure();
    return List.generate(12, (_) => chars[r.nextInt(chars.length)]).join();
  }

  // ---- users ----
  static Stream<AppUser?> user(String uid) =>
      db.doc('users/$uid').snapshots().map((d) => d.exists ? AppUser.fromDoc(d) : null);

  static Future<void> createProfile(String uid, String name, String email, String role) => db.doc('users/$uid').set({
    'name': name,
    'email': normEmail(email),
    'role': role,
    'createdAt': FieldValue.serverTimestamp(),
  });

  static Stream<List<AppUser>> allUsers() => db
      .collection('users')
      .snapshots()
      .map((s) => s.docs.map(AppUser.fromDoc).toList()..sort((a, b) => a.email.compareTo(b.email)));

  static Future<void> setRole(String uid, String role) => db.doc('users/$uid').update({'role': role});

  // ---- weddings ----
  static Stream<Wedding> wedding(String id) => _wedding(id).snapshots().map(Wedding.fromDoc);

  static Stream<List<Wedding>> coupleWeddings(String email) => db
      .collection('weddings')
      .where('coupleEmails', arrayContains: normEmail(email))
      .snapshots()
      .map((s) => s.docs.map(Wedding.fromDoc).toList());

  static Stream<List<Wedding>> allWeddings() =>
      db.collection('weddings').snapshots().map((s) => s.docs.map(Wedding.fromDoc).toList());

  static Map<String, dynamic> _weddingFields({
    required String brideName,
    required String groomName,
    required String venue,
    required DateTime? weddingDate,
    required List<String> coupleEmails,
    required String destination,
    required num goalAmount,
    required num minSponsorAmount,
  }) => {
    'brideName': brideName.trim(),
    'groomName': groomName.trim(),
    'venue': venue.trim(),
    'weddingDate': weddingDate == null ? null : Timestamp.fromDate(weddingDate),
    'coupleEmails': coupleEmails.map(normEmail).where((e) => e.isNotEmpty).toSet().toList(),
    'honeymoon': {'destination': destination.trim(), 'goalAmount': goalAmount, 'currency': 'INR'},
    'minSponsorAmount': minSponsorAmount,
  };

  static Future<String> createWedding({
    required String brideName,
    required String groomName,
    required String venue,
    required DateTime? weddingDate,
    required List<String> coupleEmails,
    required String destination,
    required num goalAmount,
    required num minSponsorAmount,
  }) async {
    final ref = db.collection('weddings').doc();
    await ref.set({
      ..._weddingFields(
        brideName: brideName,
        groomName: groomName,
        venue: venue,
        weddingDate: weddingDate,
        coupleEmails: coupleEmails,
        destination: destination,
        goalAmount: goalAmount,
        minSponsorAmount: minSponsorAmount,
      ),
      'totals': {'funded': 0, 'sponsorsCount': 0},
      'program': [],
      'menu': [],
      'createdAt': FieldValue.serverTimestamp(),
    });
    // Separate write: the rule for private/ checks the wedding already exists.
    await _gate(ref.id).set({'code': _newCode()});
    return ref.id;
  }

  static Future<void> updateWedding(
    String id, {
    required String brideName,
    required String groomName,
    required String venue,
    required DateTime? weddingDate,
    required List<String> coupleEmails,
    required String destination,
    required num goalAmount,
    required num minSponsorAmount,
  }) => _wedding(id).update(
    _weddingFields(
      brideName: brideName,
      groomName: groomName,
      venue: venue,
      weddingDate: weddingDate,
      coupleEmails: coupleEmails,
      destination: destination,
      goalAmount: goalAmount,
      minSponsorAmount: minSponsorAmount,
    ),
  );

  static Future<void> setProgram(String wid, List<ProgramItem> items) =>
      _wedding(wid).update({'program': items.map((e) => e.toMap()).toList()});

  static Future<void> setMenu(String wid, List<MenuSection> items) =>
      _wedding(wid).update({'menu': items.map((e) => e.toMap()).toList()});

  // ---- gate ----
  static Stream<String?> gateCode(String wid) => _gate(wid).snapshots().map((d) => d.data()?['code'] as String?);

  static Future<void> regenerateGateCode(String wid) => _gate(wid).set({'code': _newCode()});

  // ---- guests ----
  static Stream<List<Guest>> guests(String wid) => db
      .collection('weddings/$wid/guests')
      .snapshots()
      .map((s) => s.docs.map(Guest.fromDoc).toList()..sort((a, b) => a.name.compareTo(b.name)));

  static Stream<Guest?> guest(String wid, String email) =>
      _guest(wid, email).snapshots().map((d) => d.exists ? Guest.fromDoc(d) : null);

  /// Adds a guest, or edits name/phone/family count of an existing one.
  static Future<void> saveGuest(
    String wid, {
    required String email,
    required String name,
    required String phone,
    required int familyCount,
    required bool isNew,
  }) async {
    final e = normEmail(email);
    final batch = db.batch();
    final fields = {'name': name.trim(), 'email': e, 'phone': phone.trim(), 'familyCount': familyCount};
    if (isNew) {
      batch.set(_guest(wid, e), {...fields, 'sponsoredTotal': 0, 'checkedIn': false, 'checkedInAt': null});
      batch.set(db.doc('guestIndex/${wid}_$e'), {'email': e, 'weddingId': wid});
    } else {
      batch.update(_guest(wid, e), fields);
    }
    await batch.commit();
  }

  static Future<void> deleteGuest(String wid, String email) async {
    final e = normEmail(email);
    final batch = db.batch()
      ..delete(_guest(wid, e))
      ..delete(db.doc('guestIndex/${wid}_$e'));
    await batch.commit();
  }

  /// Wedding ids the signed-in guest has been added to.
  static Stream<List<String>> guestWeddingIds(String email) => db
      .collection('guestIndex')
      .where('email', isEqualTo: normEmail(email))
      .snapshots()
      .map((s) => s.docs.map((d) => d['weddingId'] as String).toList());

  // ---- sponsorships ----
  static Stream<List<Sponsorship>> sponsorships(String wid) => db
      .collection('weddings/$wid/sponsorships')
      .snapshots()
      .map(
        (s) =>
            s.docs.map(Sponsorship.fromDoc).toList()
              ..sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now())),
      );

  static Stream<List<Sponsorship>> mySponsorships(String wid, String email) => db
      .collection('weddings/$wid/sponsorships')
      .where('guestEmail', isEqualTo: normEmail(email))
      .snapshots()
      .map(
        (s) =>
            s.docs.map(Sponsorship.fromDoc).toList()
              ..sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now())),
      );

  /// DUMMY payment: records the sponsorship as paid. No money moves.
  static Future<void> sponsorDummy(
    String wid, {
    required String email,
    required String guestName,
    required num amount,
    required String message,
  }) {
    final e = normEmail(email);
    return db.runTransaction((t) async {
      final g = await t.get(_guest(wid, e));
      await t.get(_wedding(wid));
      final before = (g.data()?['sponsoredTotal'] as num?) ?? 0;
      t.set(db.collection('weddings/$wid/sponsorships').doc(), {
        'guestEmail': e,
        'guestName': guestName,
        'amount': amount,
        'message': message.trim(),
        'status': 'paid_dummy',
        'createdAt': FieldValue.serverTimestamp(),
      });
      t.update(_guest(wid, e), {'sponsoredTotal': FieldValue.increment(amount)});
      t.update(_wedding(wid), {
        'totals.funded': FieldValue.increment(amount),
        'totals.sponsorsCount': FieldValue.increment(before == 0 ? 1 : 0),
      });
    });
  }

  /// Gate check-in. The rules accept it only with the real gate code and once
  /// the guest has sponsored the minimum.
  static Future<void> checkIn(String wid, String email, String code) =>
      _guest(wid, email).update({'checkedIn': true, 'checkedInAt': FieldValue.serverTimestamp(), 'gateCode': code});
}
