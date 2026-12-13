import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../repo.dart';
import 'common.dart';

/// Create (wedding == null) or edit the wedding and honeymoon goal.
class WeddingForm extends StatefulWidget {
  final String myEmail;
  final Wedding? wedding;
  final VoidCallback? onSaved;
  const WeddingForm({super.key, required this.myEmail, this.wedding, this.onSaved});

  @override
  State<WeddingForm> createState() => _WeddingFormState();
}

class _WeddingFormState extends State<WeddingForm> {
  final _form = GlobalKey<FormState>();
  late final w = widget.wedding;
  late final _bride = TextEditingController(text: w?.brideName);
  late final _groom = TextEditingController(text: w?.groomName);
  late final _venue = TextEditingController(text: w?.venue);
  late final _emails = TextEditingController(text: (w?.coupleEmails ?? [normEmail(widget.myEmail)]).join(', '));
  late final _destination = TextEditingController(text: w?.destination);
  late final _goal = TextEditingController(text: w == null ? '' : '${w!.goalAmount}');
  late final _min = TextEditingController(text: w == null ? '2000' : '${w!.minSponsorAmount}');
  late DateTime? _date = w?.weddingDate;
  bool _busy = false;

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;
  String? _amount(String? v) {
    final n = num.tryParse(v?.trim() ?? '');
    return (n == null || n <= 0) ? 'Enter an amount above 0' : null;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date ?? now.add(const Duration(days: 60)),
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365 * 5)),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date ?? DateTime(2000, 1, 1, 18)),
    );
    setState(() => _date = DateTime(d.year, d.month, d.day, t?.hour ?? 18, t?.minute ?? 0));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final emails = _emails.text.split(',').map(normEmail).where((e) => e.isNotEmpty).toList();
    // Only the creator is added automatically; an admin editing stays off the list.
    if (w == null && !emails.contains(normEmail(widget.myEmail))) emails.insert(0, normEmail(widget.myEmail));
    if (emails.isEmpty) return showSnack(context, 'Add at least one couple email');
    if (emails.length > 2) return showSnack(context, 'A wedding has at most two couple emails');
    setState(() => _busy = true);
    try {
      final args = (
        bride: _bride.text,
        groom: _groom.text,
        venue: _venue.text,
        dest: _destination.text,
        goal: num.parse(_goal.text.trim()),
        min: num.parse(_min.text.trim()),
      );
      if (w == null) {
        await Repo.createWedding(
          brideName: args.bride,
          groomName: args.groom,
          venue: args.venue,
          weddingDate: _date,
          coupleEmails: emails,
          destination: args.dest,
          goalAmount: args.goal,
          minSponsorAmount: args.min,
        );
      } else {
        await Repo.updateWedding(
          w!.id,
          brideName: args.bride,
          groomName: args.groom,
          venue: args.venue,
          weddingDate: _date,
          coupleEmails: emails,
          destination: args.dest,
          goalAmount: args.goal,
          minSponsorAmount: args.min,
        );
      }
      widget.onSaved?.call();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    Widget pair(Widget a, Widget b) => wide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: a),
              const SizedBox(width: 12),
              Expanded(child: b),
            ],
          )
        : Column(children: [a, const SizedBox(height: 12), b]);
    const gap = SizedBox(height: 12);

    return Form(
      key: _form,
      child: Constrained(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('The wedding', style: Theme.of(context).textTheme.titleLarge),
            gap,
            pair(
              TextFormField(
                controller: _bride,
                decoration: const InputDecoration(labelText: 'Bride\'s name'),
                validator: _required,
              ),
              TextFormField(
                controller: _groom,
                decoration: const InputDecoration(labelText: 'Groom\'s name'),
                validator: _required,
              ),
            ),
            gap,
            TextFormField(
              controller: _venue,
              decoration: const InputDecoration(labelText: 'Venue'),
              validator: _required,
            ),
            gap,
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event),
              label: Text(_date == null ? 'Pick the wedding date and time' : dateFmt.format(_date!)),
            ),
            gap,
            TextFormField(
              controller: _emails,
              decoration: const InputDecoration(
                labelText: 'Couple emails',
                helperText:
                    'Your email and your partner\'s, separated by a comma. Both accounts can manage the wedding.',
              ),
            ),
            const SizedBox(height: 24),
            Text('The honeymoon fund', style: Theme.of(context).textTheme.titleLarge),
            gap,
            TextFormField(
              controller: _destination,
              decoration: const InputDecoration(labelText: 'Honeymoon destination'),
              validator: _required,
            ),
            gap,
            pair(
              TextFormField(
                controller: _goal,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Total amount needed (₹)'),
                validator: _amount,
              ),
              TextFormField(
                controller: _min,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Minimum sponsorship per guest (₹)',
                  helperText: 'Unlocks gate check-in, program and menu',
                ),
                validator: _amount,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _busy ? null : _save, child: Text(w == null ? 'Create wedding' : 'Save changes')),
          ],
        ),
      ),
    );
  }
}
