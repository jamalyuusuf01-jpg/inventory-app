import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'common_widgets.dart';

class BusinessScreen extends StatefulWidget {
  const BusinessScreen({super.key});

  @override
  State<BusinessScreen> createState() => _BusinessScreenState();
}

class _BusinessScreenState extends State<BusinessScreen> {
  final _ref = FirebaseFirestore.instance
      .collection('settings')
      .doc('business');
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _footer = TextEditingController(text: 'Thank you for your purchase!');

  bool _loading = true;
  bool _saving = false;
  bool _ok = true;
  String _message = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await _ref.get();
      final d = s.data();
      if (d != null) {
        _name.text = (d['name'] ?? '').toString();
        _address.text = (d['address'] ?? '').toString();
        _phone.text = (d['phone'] ?? '').toString();
        _footer.text = (d['footer'] ?? '').toString();
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() {
        _ok = false;
        _message = 'Shop name is required';
      });
      return;
    }
    setState(() {
      _saving = true;
      _message = '';
    });
    try {
      await _ref.set({
        'name': _name.text.trim(),
        'address': _address.text.trim(),
        'phone': _phone.text.trim(),
        'footer': _footer.text.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (!mounted) return;
      setState(() {
        _saving = false;
        _ok = true;
        _message = 'Saved. New receipts will use these details.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _ok = false;
        _message = 'Could not save: ${cleanError(e)}';
      });
    }
  }

  Widget _preview() {
    final name = _name.text.trim();
    final address = _address.text.trim();
    final phone = _phone.text.trim();
    final footer = _footer.text.trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            name.isEmpty ? 'Your shop name' : name,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          if (address.isNotEmpty) Text(address),
          if (phone.isNotEmpty) Text('Tel: $phone'),
          const Divider(),
          const Text('Receipt INV-000001'),
          const Divider(),
          if (footer.isNotEmpty)
            Text(footer, style: const TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final green = Theme.of(context).colorScheme.primary;
    const gap = SizedBox(height: 12);

    return Scaffold(
      appBar: AppBar(title: const Text('Business information')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 500),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    TextField(
                      controller: _name,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Shop name',
                        prefixIcon: Icon(Icons.storefront_outlined),
                      ),
                    ),
                    gap,
                    TextField(
                      controller: _address,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Address',
                        prefixIcon: Icon(Icons.place_outlined),
                      ),
                    ),
                    gap,
                    TextField(
                      controller: _phone,
                      onChanged: (_) => setState(() {}),
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Phone',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                    ),
                    gap,
                    TextField(
                      controller: _footer,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Receipt footer message',
                        prefixIcon: Icon(Icons.notes),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Receipt preview',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    _preview(),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Saving...' : 'Save'),
                    ),
                    if (_message.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          _message,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _ok ? green : Colors.redAccent,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}
