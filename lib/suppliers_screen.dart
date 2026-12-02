import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'common_widgets.dart';

class SuppliersScreen extends StatelessWidget {
  const SuppliersScreen({super.key});

  CollectionReference<Map<String, dynamic>> get _col =>
      FirebaseFirestore.instance.collection('suppliers');

  Future<void> _delete(
    BuildContext context,
    DocumentSnapshot<Map<String, dynamic>> d,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete supplier?'),
        content: Text('${d.data()!['name']} will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await d.reference.delete();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Only an admin can delete suppliers')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final green = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: const Text('Suppliers')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            showDialog(context: context, builder: (_) => const _SupplierForm()),
        icon: const Icon(Icons.add),
        label: const Text('Add supplier'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _col.orderBy('name').snapshots(),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('No suppliers yet'));
          }

          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 90),
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final d = docs[i];
              final s = d.data();
              final details = [
                (s['phone'] ?? '').toString(),
                (s['email'] ?? '').toString(),
                (s['address'] ?? '').toString(),
              ].where((t) => t.isNotEmpty).join(' • ');

              return StatusCard(
                color: green,
                child: Row(
                  children: [
                    Icon(Icons.local_shipping_outlined, color: green),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s['name'].toString(),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          if (details.isNotEmpty)
                            Text(
                              details,
                              style: const TextStyle(color: Colors.grey),
                            ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (v) {
                        if (v == 'edit') {
                          showDialog(
                            context: context,
                            builder: (_) => _SupplierForm(supplier: d),
                          );
                        }
                        if (v == 'delete') _delete(context, d);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _SupplierForm extends StatefulWidget {
  final DocumentSnapshot<Map<String, dynamic>>? supplier;
  const _SupplierForm({this.supplier});

  @override
  State<_SupplierForm> createState() => _SupplierFormState();
}

class _SupplierFormState extends State<_SupplierForm> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  String _error = '';
  bool _saving = false;

  bool get _isEdit => widget.supplier != null;

  @override
  void initState() {
    super.initState();
    final s = widget.supplier?.data();
    if (s != null) {
      _name.text = (s['name'] ?? '').toString();
      _phone.text = (s['phone'] ?? '').toString();
      _email.text = (s['email'] ?? '').toString();
      _address.text = (s['address'] ?? '').toString();
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Supplier name is required');
      return;
    }
    setState(() {
      _saving = true;
      _error = '';
    });

    final data = {
      'name': name,
      'phone': _phone.text.trim(),
      'email': _email.text.trim(),
      'address': _address.text.trim(),
    };

    try {
      final col = FirebaseFirestore.instance.collection('suppliers');
      if (_isEdit) {
        await widget.supplier!.reference.update(data);
      } else {
        await col.add({...data, 'createdAt': FieldValue.serverTimestamp()});
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = cleanError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 10);
    return AlertDialog(
      title: Text(_isEdit ? 'Edit supplier' : 'Add supplier'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Supplier name'),
              ),
              gap,
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone'),
              ),
              gap,
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              gap,
              TextField(
                controller: _address,
                decoration: const InputDecoration(labelText: 'Address'),
              ),
              if (_error.isNotEmpty) ...[
                gap,
                Text(_error, style: const TextStyle(color: Colors.redAccent)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          style: ElevatedButton.styleFrom(minimumSize: const Size(100, 44)),
          child: Text(_saving ? 'Saving...' : 'Save'),
        ),
      ],
    );
  }
}
