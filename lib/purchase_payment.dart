// FILE: lib/purchase_payment.dart
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

const Color _green = Color(0xFF0B8F43);

double _n(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0.0;
String _m(double v) => v.toStringAsFixed(2);
String _two(int n) => n.toString().padLeft(2, '0');

String _when(dynamic ts) {
  if (ts is! Timestamp) return 'just now';
  final d = ts.toDate();
  return '${_two(d.day)}/${_two(d.month)}/${d.year} ${_two(d.hour)}:${_two(d.minute)}';
}

// What is still owed. Purchases saved without payment details count as unpaid.
double _balanceOf(Map<String, dynamic> p) {
  final total = _n(p['total']);
  final paid = _n(p['amountPaid']);
  final rb = p['remainingBalance'];
  return rb is num ? rb.toDouble() : max(0.0, total - paid);
}

// Call this from the purchase details dialog.
Future<void> showRecordPayment(
  BuildContext context,
  String purchaseNumber,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final q = await FirebaseFirestore.instance
        .collection('purchases')
        .where('purchaseNumber', isEqualTo: purchaseNumber)
        .limit(1)
        .get();

    if (q.docs.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Purchase not found')),
      );
      return;
    }
    if (!context.mounted) return;

    await showDialog(
      context: context,
      builder: (_) => _PaymentDialog(purchaseId: q.docs.first.id),
    );
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('Could not open payments: $e')),
    );
  }
}

class _PaymentDialog extends StatefulWidget {
  final String purchaseId;
  const _PaymentDialog({required this.purchaseId});

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String _method = 'Cash';
  bool _filled = false;
  bool _saving = false;
  String _error = '';

  // Created once, so the same payment can never be saved twice.
  late final String _paymentId = FirebaseFirestore.instance
      .collection('purchase_payments')
      .doc()
      .id;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pay(double amount) async {
    final db = FirebaseFirestore.instance;
    final user = FirebaseAuth.instance.currentUser;
    final purchaseRef = db.collection('purchases').doc(widget.purchaseId);
    final paymentRef = db.collection('purchase_payments').doc(_paymentId);
    final now = DateTime.now();
    final dateKey = '${now.year}-${_two(now.month)}-${_two(now.day)}';

    await db.runTransaction<void>((tx) async {
      // 1. READ everything first
      final paySnap = await tx.get(paymentRef);
      if (paySnap.exists) throw Exception('This payment was already saved');

      final pSnap = await tx.get(purchaseRef);
      if (!pSnap.exists) throw Exception('Purchase not found');
      final p = pSnap.data()!;

      final balance = _balanceOf(p);
      final paid = _n(p['amountPaid']);
      if (amount > balance + 0.0001) {
        throw Exception('The amount is more than the balance (${_m(balance)})');
      }

      final supplierId = (p['supplierId'] ?? '').toString();
      DocumentSnapshot<Map<String, dynamic>>? supSnap;
      if (supplierId.isNotEmpty) {
        supSnap = await tx.get(db.collection('suppliers').doc(supplierId));
      }

      // 2. WRITE everything (all together, or nothing)
      double newBalance = double.parse((balance - amount).toStringAsFixed(2));
      if (newBalance < 0.005) newBalance = 0;

      tx.update(purchaseRef, {
        'amountPaid': double.parse((paid + amount).toStringAsFixed(2)),
        'remainingBalance': newBalance,
        'paymentStatus': newBalance == 0 ? 'paid' : 'partial',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (supSnap != null && supSnap.exists) {
        final old = _n(supSnap.data()?['outstandingBalance']);
        tx.update(supSnap.reference, {
          'outstandingBalance': max(0.0, old - amount),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      tx.set(paymentRef, {
        'purchaseId': widget.purchaseId,
        'purchaseNumber': (p['purchaseNumber'] ?? '').toString(),
        'supplierId': supplierId,
        'supplierName': (p['supplierName'] ?? '').toString(),
        'amount': amount,
        'method': _method,
        'note': _note.text.trim(),
        'userId': user?.uid ?? 'unknown',
        'userEmail': user?.email ?? '',
        'dateKey': dateKey,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> _save(double balance) async {
    if (_saving) return;
    final amount = double.tryParse(_amount.text.trim());

    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter an amount above 0');
      return;
    }
    if (amount > balance + 0.0001) {
      setState(
        () => _error = 'The amount is more than the balance (${_m(balance)})',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = '';
    });

    try {
      await _pay(amount);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Payment of ${_m(amount)} saved'),
          backgroundColor: _green,
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Widget _kv(String label, String value, {Color? color, bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.black54)),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _history() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('purchase_payments')
          .where('purchaseId', isEqualTo: widget.purchaseId)
          .snapshots(),
      builder: (context, snap) {
        final docs = [...(snap.data?.docs ?? [])];
        docs.sort((a, b) {
          final ta = a.data()['createdAt'];
          final tb = b.data()['createdAt'];
          final da = ta is Timestamp ? ta.toDate() : DateTime.now();
          final db = tb is Timestamp ? tb.toDate() : DateTime.now();
          return db.compareTo(da);
        });

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            const Text(
              'Payment history',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 6),
            if (docs.isEmpty)
              const Text(
                'No payments recorded yet',
                style: TextStyle(color: Colors.grey),
              ),
            for (final d in docs)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${d.data()['method'] ?? ''}  •  ${_when(d.data()['createdAt'])}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            'By ${d.data()['userEmail'] ?? ''}',
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 12,
                            ),
                          ),
                          if ((d.data()['note'] ?? '').toString().isNotEmpty)
                            Text(
                              '${d.data()['note']}',
                              style: const TextStyle(
                                color: Colors.grey,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      _m(_n(d.data()['amount'])),
                      style: const TextStyle(
                        color: _green,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('purchases')
          .doc(widget.purchaseId)
          .snapshots(),
      builder: (context, snap) {
        final p = snap.data?.data();
        if (p == null) {
          return const AlertDialog(
            content: SizedBox(
              height: 80,
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final total = _n(p['total']);
        final paid = _n(p['amountPaid']);
        final balance = _balanceOf(p);

        if (!_filled) {
          _amount.text = balance > 0 ? _m(balance) : '';
          _filled = true;
        }

        return AlertDialog(
          title: Text((p['purchaseNumber'] ?? 'Purchase').toString()),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _kv('Supplier', (p['supplierName'] ?? '').toString()),
                  _kv('Total', _m(total)),
                  _kv('Paid so far', _m(paid)),
                  _kv(
                    balance > 0 ? 'Still unpaid' : 'Status',
                    balance > 0 ? _m(balance) : 'Fully paid',
                    color: balance > 0 ? Colors.red : _green,
                    bold: true,
                  ),
                  if (balance > 0) ...[
                    const Divider(height: 28),
                    TextField(
                      controller: _amount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Amount to pay',
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Payment method',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final m in const ['Cash', 'Card', 'Mobile Money'])
                          ChoiceChip(
                            label: Text(m),
                            selected: _method == m,
                            selectedColor: _green.withOpacity(0.18),
                            onSelected: _saving
                                ? null
                                : (_) => setState(() => _method = m),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _note,
                      decoration: const InputDecoration(
                        labelText: 'Note (optional)',
                      ),
                    ),
                  ],
                  if (_error.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  ],
                  _history(),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context),
              child: const Text('Close'),
            ),
            if (balance > 0)
              ElevatedButton(
                onPressed: _saving ? null : () => _save(balance),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(130, 44),
                ),
                child: Text(_saving ? 'Saving...' : 'Save payment'),
              ),
          ],
        );
      },
    );
  }
}
