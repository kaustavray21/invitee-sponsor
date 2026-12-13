import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

String normEmail(String e) => e.trim().toLowerCase();

final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
String money(num v) => _inr.format(v);

DateTime? _date(dynamic v) => v is Timestamp ? v.toDate() : null;
num _num(dynamic v) => v is num ? v : 0;

class AppUser {
  final String uid, name, email, role;
  AppUser({required this.uid, required this.name, required this.email, required this.role});

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return AppUser(uid: d.id, name: m['name'] ?? '', email: m['email'] ?? '', role: m['role'] ?? 'guest');
  }
}

class ProgramItem {
  final String time, title;
  ProgramItem(this.time, this.title);
  Map<String, dynamic> toMap() => {'time': time, 'title': title};
}

class MenuSection {
  final String course, items;
  MenuSection(this.course, this.items);
  Map<String, dynamic> toMap() => {'course': course, 'items': items};
}

class Wedding {
  final String id, brideName, groomName, venue, destination, currency;
  final DateTime? weddingDate;
  final List<String> coupleEmails;
  final num goalAmount, minSponsorAmount, funded;
  final int sponsorsCount;
  final List<ProgramItem> program;
  final List<MenuSection> menu;

  Wedding({
    required this.id,
    required this.brideName,
    required this.groomName,
    required this.venue,
    required this.destination,
    required this.currency,
    required this.weddingDate,
    required this.coupleEmails,
    required this.goalAmount,
    required this.minSponsorAmount,
    required this.funded,
    required this.sponsorsCount,
    required this.program,
    required this.menu,
  });

  String get title => '$groomName & $brideName';
  double get progress => goalAmount <= 0 ? 0 : (funded / goalAmount).clamp(0, 1).toDouble();

  factory Wedding.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    final h = (m['honeymoon'] as Map?) ?? {};
    final t = (m['totals'] as Map?) ?? {};
    return Wedding(
      id: d.id,
      brideName: m['brideName'] ?? '',
      groomName: m['groomName'] ?? '',
      venue: m['venue'] ?? '',
      destination: h['destination'] ?? '',
      currency: h['currency'] ?? 'INR',
      weddingDate: _date(m['weddingDate']),
      coupleEmails: List<String>.from(m['coupleEmails'] ?? const []),
      goalAmount: _num(h['goalAmount']),
      minSponsorAmount: _num(m['minSponsorAmount']),
      funded: _num(t['funded']),
      sponsorsCount: _num(t['sponsorsCount']).toInt(),
      program: [for (final p in (m['program'] as List? ?? const [])) ProgramItem(p['time'] ?? '', p['title'] ?? '')],
      menu: [for (final p in (m['menu'] as List? ?? const [])) MenuSection(p['course'] ?? '', p['items'] ?? '')],
    );
  }
}

class Guest {
  final String email, name, phone;
  final int familyCount;
  final num sponsoredTotal;
  final bool checkedIn;
  final DateTime? checkedInAt;

  Guest({
    required this.email,
    required this.name,
    required this.phone,
    required this.familyCount,
    required this.sponsoredTotal,
    required this.checkedIn,
    required this.checkedInAt,
  });

  int get partySize => 1 + familyCount;
  String get label => familyCount > 0 ? '$name + $familyCount' : name;
  bool unlocked(Wedding w) => sponsoredTotal >= w.minSponsorAmount;

  factory Guest.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Guest(
      email: d.id,
      name: m['name'] ?? '',
      phone: m['phone'] ?? '',
      familyCount: _num(m['familyCount']).toInt(),
      sponsoredTotal: _num(m['sponsoredTotal']),
      checkedIn: m['checkedIn'] == true,
      checkedInAt: _date(m['checkedInAt']),
    );
  }
}

class Sponsorship {
  final String id, guestEmail, guestName, message;
  final num amount;
  final DateTime? createdAt;

  Sponsorship({
    required this.id,
    required this.guestEmail,
    required this.guestName,
    required this.message,
    required this.amount,
    required this.createdAt,
  });

  factory Sponsorship.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Sponsorship(
      id: d.id,
      guestEmail: m['guestEmail'] ?? '',
      guestName: m['guestName'] ?? '',
      message: m['message'] ?? '',
      amount: _num(m['amount']),
      createdAt: _date(m['createdAt']),
    );
  }
}

/// Payload encoded in the gate QR: `invitee-sponsor:gate:<weddingId>:<code>`.
class GatePayload {
  final String weddingId, code;
  GatePayload(this.weddingId, this.code);

  String encode() => 'invitee-sponsor:gate:$weddingId:$code';

  static GatePayload? parse(String raw) {
    final parts = raw.trim().split(':');
    if (parts.length != 4 || parts[0] != 'invitee-sponsor' || parts[1] != 'gate') return null;
    if (parts[2].isEmpty || parts[3].isEmpty) return null;
    return GatePayload(parts[2], parts[3]);
  }
}
