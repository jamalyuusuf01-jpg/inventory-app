import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'common_widgets.dart';

const _green = Color(0xFF0F8A3C);
const _greenLight = Color(0xFF18A049);

double _n(dynamic v) => v is num ? v.toDouble() : 0.0;
String _m(double v) => v.toStringAsFixed(2);
double _r2(double v) => (v * 100).round() / 100;
String _two(int n) => n.toString().padLeft(2, '0');
String _stamp(DateTime d) =>
    '${d.year}-${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}';
String _err(Object e) => e.toString().replaceFirst('Exception: ', '');

// ------------------------------------------------------------ DATA

class _Line {
  final String productId;
  final String name;
  final int qty;
  final double price;
  const _Line(this.productId, this.name, this.qty, this.price);
  double get total => qty * price;
}

class _SaleResult {
  final String invoice;
  final String date;
  final String customer;
  final String method;
  final List<_Line> lines;
  final double subtotal;
  final double discount;
  final double total;
  final double paid;
  final double change;
  const _SaleResult({
    required this.invoice,
    required this.date,
    required this.customer,
    required this.method,
    required this.lines,
    required this.subtotal,
    required this.discount,
    required this.total,
    required this.paid,
    required this.change,
  });
}

// Saves the sale, lowers the stock and writes the history in ONE step.
// If anything fails, nothing is saved.
// It only touches products, stock_movements and sales (no other collection).
Future<_SaleResult> _completeSale({
  required List<_Line> lines,
  required String customer,
  required String method,
  required double discountIn,
  required double? paidIn,
}) async {
  final db = FirebaseFirestore.instance;
  final now = DateTime.now();
  final dateKey = '${now.year}-${_two(now.month)}-${_two(now.day)}';
  final invoice =
      'INV-${_two(now.year % 100)}${_two(now.month)}${_two(now.day)}-${_two(now.hour)}${_two(now.minute)}${_two(now.second)}';
  final user = FirebaseAuth.instance.currentUser;

  return db.runTransaction<_SaleResult>((tx) async {
    // ---- all reads first
    final snaps = <DocumentSnapshot<Map<String, dynamic>>>[];
    for (final l in lines) {
      final s = await tx.get(db.collection('products').doc(l.productId));
      if (!s.exists) throw Exception('"${l.name}" no longer exists');
      final have = _n(s.data()!['quantity']).toInt();
      if (have < l.qty) {
        throw Exception('Not enough stock for ${l.name} (only $have left)');
      }
      snaps.add(s);
    }

    // ---- numbers (fresh prices and costs from the database)
    final items = <Map<String, dynamic>>[];
    final fresh = <_Line>[];
    double subtotal = 0, cogs = 0;
    for (int i = 0; i < lines.length; i++) {
      final p = snaps[i].data()!;
      final price = _n(p['sellingPrice']);
      final cost = _n(p['purchasePrice']);
      final q = lines[i].qty;
      final lineTotal = _r2(q * price);
      final lineCost = _r2(q * cost);
      subtotal += lineTotal;
      cogs += lineCost;
      fresh.add(_Line(lines[i].productId, lines[i].name, q, price));
      items.add({
        'productId': lines[i].productId,
        'name': lines[i].name,
        'qty': q,
        'unitPrice': price,
        'unitCost': cost,
        'lineTotal': lineTotal,
        'lineCost': lineCost,
      });
    }
    subtotal = _r2(subtotal);
    cogs = _r2(cogs);
    final discount = _r2(discountIn.clamp(0, subtotal).toDouble());
    final total = _r2(subtotal - discount);
    final paid = paidIn ?? total;
    if (paid < total) throw Exception('Amount paid is less than the total');
    final change = _r2(paid - total);

    // ---- then all writes
    for (int i = 0; i < lines.length; i++) {
      final have = _n(snaps[i].data()!['quantity']).toInt();
      final q = lines[i].qty;
      tx.update(snaps[i].reference, {'quantity': have - q});
      tx.set(db.collection('stock_movements').doc(), {
        'productId': lines[i].productId,
        'productName': lines[i].name,
        'type': 'sale',
        'change': -q,
        'reference': invoice,
        'previousStock': have,
        'newStock': have - q,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    tx.set(db.collection('sales').doc(), {
      'invoiceNumber': invoice,
      'customerName': customer,
      'paymentMethod': method,
      'items': items,
      'subtotal': subtotal,
      'discount': discount,
      'total': total,
      'cogs': cogs,
      'grossProfit': _r2(total - cogs),
      'amountPaid': paid,
      'change': change,
      'dateKey': dateKey,
      'createdBy': user?.email ?? '',
      'createdAt': FieldValue.serverTimestamp(),
    });

    return _SaleResult(
      invoice: invoice,
      date: _stamp(now),
      customer: customer,
      method: method,
      lines: fresh,
      subtotal: subtotal,
      discount: discount,
      total: total,
      paid: paid,
      change: change,
    );
  });
}

// ------------------------------------------------------------ SALES SCREEN

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  String _search = '';
  final Map<String, int> _cart = {};

  void _change(String id, int delta, int stock) {
    setState(() {
      final next = (_cart[id] ?? 0) + delta;
      if (next <= 0) {
        _cart.remove(id);
      } else if (next <= stock) {
        _cart[id] = next;
      }
    });
  }

  Widget _header() {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      padding: EdgeInsets.fromLTRB(16, top + 14, 16, 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_green, _greenLight],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Sales',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (v) => setState(() => _search = v.toLowerCase()),
            decoration: InputDecoration(
              hintText: 'Search products...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(DocumentSnapshot<Map<String, dynamic>> d) {
    final p = d.data()!;
    final stock = _n(p['quantity']).toInt();
    final inCart = _cart[d.id] ?? 0;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          ProductImage(url: (p['imageUrl'] ?? '').toString(), size: 54),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (p['name'] ?? '').toString(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                Text(
                  _m(_n(p['sellingPrice'])),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _green,
                  ),
                ),
                Text(
                  stock <= 0 ? 'Out of stock' : 'Stock $stock',
                  style: TextStyle(
                    color: stock <= 0 ? Colors.red : Colors.grey,
                  ),
                ),
              ],
            ),
          ),
          if (inCart > 0) ...[
            IconButton(
              onPressed: () => _change(d.id, -1, stock),
              icon: const Icon(Icons.remove_circle_outline),
            ),
            Text(
              '$inCart',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ],
          IconButton(
            onPressed: stock <= 0 ? null : () => _change(d.id, 1, stock),
            icon: Icon(
              Icons.add_circle,
              color: stock <= 0 ? Colors.grey : _green,
              size: 30,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          _header(),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('products')
                  .orderBy('name')
                  .snapshots(),
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(child: Text('Error: ${snap.error}'));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snap.data!.docs;

                final lines = <_Line>[];
                for (final d in docs) {
                  final q = _cart[d.id];
                  if (q == null) continue;
                  final p = d.data();
                  lines.add(
                    _Line(
                      d.id,
                      (p['name'] ?? '').toString(),
                      q,
                      _n(p['sellingPrice']),
                    ),
                  );
                }
                final subtotal = lines.fold(0.0, (s, l) => s + l.total);
                final units = lines.fold(0, (s, l) => s + l.qty);

                final shown = docs.where((d) {
                  final p = d.data();
                  return '${p['name']} ${p['sku']}'.toLowerCase().contains(
                    _search,
                  );
                }).toList();

                return Column(
                  children: [
                    Expanded(
                      child: shown.isEmpty
                          ? const Center(child: Text('No products found'))
                          : ListView.builder(
                              padding: const EdgeInsets.only(top: 8),
                              itemCount: shown.length,
                              itemBuilder: (context, i) => _card(shown[i]),
                            ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          top: BorderSide(color: Color(0xFFE3E9E5)),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$units item${units == 1 ? '' : 's'}',
                                  style: const TextStyle(
                                    color: Colors.grey,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  _m(subtotal),
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    color: _green,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: lines.isEmpty
                                ? null
                                : () async {
                                    final done = await Navigator.push<bool>(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            CheckoutScreen(lines: lines),
                                      ),
                                    );
                                    if (done == true && mounted) {
                                      setState(_cart.clear);
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(160, 48),
                            ),
                            child: const Text('Checkout'),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ CHECKOUT

class CheckoutScreen extends StatefulWidget {
  final List<_Line> lines;
  const CheckoutScreen({super.key, required this.lines});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _customer = TextEditingController(text: 'Walk-in Customer');
  final _discount = TextEditingController();
  final _paid = TextEditingController();
  String _method = 'Cash';
  String _error = '';
  bool _saving = false;

  double get _subtotal => widget.lines.fold(0.0, (s, l) => s + l.total);
  double get _disc {
    final d = double.tryParse(_discount.text.trim()) ?? 0;
    return d < 0 ? 0 : (d > _subtotal ? _subtotal : d);
  }

  double get _total => _r2(_subtotal - _disc);
  double? get _paidValue {
    final t = _paid.text.trim();
    return t.isEmpty ? null : double.tryParse(t);
  }

  double get _change {
    final paid = _paidValue ?? _total;
    return paid > _total ? _r2(paid - _total) : 0;
  }

  @override
  void dispose() {
    _customer.dispose();
    _discount.dispose();
    _paid.dispose();
    super.dispose();
  }

  Future<void> _complete() async {
    final discText = _discount.text.trim();
    final discIn = discText.isEmpty ? 0.0 : double.tryParse(discText);
    final paidText = _paid.text.trim();
    final paidIn = paidText.isEmpty ? null : double.tryParse(paidText);

    if (discIn == null || discIn < 0) {
      setState(() => _error = 'Check the discount');
      return;
    }
    if (paidText.isNotEmpty && (paidIn == null || paidIn < 0)) {
      setState(() => _error = 'Check the amount paid');
      return;
    }
    if ((paidIn ?? _total) < _total) {
      setState(() => _error = 'Amount paid is less than the total');
      return;
    }

    setState(() {
      _saving = true;
      _error = '';
    });

    try {
      final customer = _customer.text.trim();
      final result = await _completeSale(
        lines: widget.lines,
        customer: customer.isEmpty ? 'Walk-in Customer' : customer,
        method: _method,
        discountIn: discIn,
        paidIn: paidIn,
      );
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => ReceiptScreen(sale: result)),
        result: true,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _err(e);
      });
    }
  }

  Widget _box(Widget child) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
      fontSize: bold ? 18 : 14,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _box(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Order',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (final l in widget.lines)
                      _row('${l.name}  x ${l.qty}', _m(l.total)),
                    const Divider(height: 22),
                    _row('Subtotal', _m(_subtotal)),
                    _row('Discount', _m(_disc)),
                    _row('Total', _m(_total), bold: true),
                  ],
                ),
              ),
              _box(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _customer,
                      decoration: const InputDecoration(labelText: 'Customer'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _discount,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Discount (amount, optional)',
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Payment Method',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final m in const ['Cash', 'Card', 'Mobile Money'])
                          ChoiceChip(
                            label: Text(m),
                            selected: _method == m,
                            showCheckmark: false,
                            selectedColor: _green,
                            backgroundColor: const Color(0xFFF1F6F2),
                            labelStyle: TextStyle(
                              color: _method == m
                                  ? Colors.white
                                  : Colors.black87,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (_) => setState(() => _method = m),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _paid,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Amount Paid',
                        hintText: 'Leave empty if exactly ${_m(_total)}',
                      ),
                    ),
                    const SizedBox(height: 10),
                    _row('Change', _m(_change)),
                    if (_error.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error,
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 70),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: ElevatedButton(
            onPressed: _saving ? null : _complete,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            child: Text(_saving ? 'Saving...' : 'Complete Sale'),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ RECEIPT

class ReceiptScreen extends StatelessWidget {
  final _SaleResult sale;
  const ReceiptScreen({super.key, required this.sale});

  Future<void> _print(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final doc = pw.Document(title: sale.invoice);
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a5,
          margin: const pw.EdgeInsets.all(28),
          build: (c) => <pw.Widget>[
            pw.Text(
              'Sale Receipt',
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.Text('Invoice: ${sale.invoice}'),
            pw.Text('Date: ${sale.date}'),
            pw.Text('Customer: ${sale.customer}'),
            pw.Text('Payment: ${sale.method}'),
            pw.SizedBox(height: 12),
            pw.TableHelper.fromTextArray(
              headers: ['Item', 'Qty', 'Price', 'Total'],
              data: [
                for (final l in sale.lines)
                  [l.name, '${l.qty}', _m(l.price), _m(l.total)],
              ],
              cellAlignment: pw.Alignment.centerLeft,
            ),
            pw.SizedBox(height: 12),
            pw.Text('Subtotal: ${_m(sale.subtotal)}'),
            pw.Text('Discount: ${_m(sale.discount)}'),
            pw.Text(
              'Total: ${_m(sale.total)}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14),
            ),
            pw.Text('Paid: ${_m(sale.paid)}'),
            pw.Text('Change: ${_m(sale.change)}'),
            pw.SizedBox(height: 16),
            pw.Text('Thank you!'),
          ],
        ),
      );
      final bytes = await doc.save();
      await Printing.sharePdf(bytes: bytes, filename: '${sale.invoice}.pdf');
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not create the receipt: ${_err(e)}')),
      );
    }
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.black54)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sale Receipt')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    const CircleAvatar(
                      radius: 36,
                      backgroundColor: _green,
                      child: Icon(Icons.check, color: Colors.white, size: 44),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Sale Completed!',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('Invoice #${sale.invoice}'),
                    Text(
                      'Date: ${sale.date}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F6F2),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            'Total Amount',
                            style: TextStyle(color: Colors.black54),
                          ),
                          Text(
                            _m(sale.total),
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              color: _green,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _row('Customer', sale.customer),
                    _row('Payment', sale.method),
                    _row('Paid', _m(sale.paid)),
                    _row('Change', _m(sale.change)),
                    if (sale.discount > 0) _row('Discount', _m(sale.discount)),
                    const Divider(height: 24),
                    for (final l in sale.lines)
                      _row('${l.name}  x ${l.qty}', _m(l.total)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () => _print(context),
                icon: const Icon(Icons.print),
                label: const Text('Print Receipt'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
