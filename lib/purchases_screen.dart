import 'dart:math';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'common_widgets.dart' show ProductImage, cleanError;

// ============================================================
// HELPERS
// ============================================================

double _n(dynamic value) =>
    value is num ? value.toDouble() : double.tryParse('$value') ?? 0.0;

String _m(double value) => value.toStringAsFixed(2);

String _qtyText(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toString();

String _two(int n) => n.toString().padLeft(2, '0');

String _date(dynamic timestamp) {
  if (timestamp is! Timestamp) return 'Date unavailable';
  final d = timestamp.toDate();
  return '${_two(d.day)}/${_two(d.month)}/${d.year}';
}

List<Map<String, dynamic>> _itemsOf(Map<String, dynamic> purchase) {
  final raw = purchase['items'];

  if (raw is List) {
    return raw.whereType<Map>().map<Map<String, dynamic>>((item) {
      final m = Map<String, dynamic>.from(item);
      return <String, dynamic>{
        'productName': m['productName'] ?? m['name'] ?? 'Product',
        'quantity': m['quantity'] ?? m['qty'] ?? 0,
        'unitCost': m['unitCost'] ?? 0,
      };
    }).toList();
  }

  // Support purchases created by the older single-product version.
  return [
    {
      'productName': purchase['productName'] ?? 'Product',
      'quantity': purchase['quantity'] ?? 0,
      'unitCost': purchase['unitCost'] ?? 0,
    },
  ];
}

const Color _green = Color(0xFF108A3E);
const Color _border = Color(0xFFE5EBE7);

// ============================================================
// ADMIN GUARD
// ============================================================

class _AdminOnly extends StatelessWidget {
  final Widget child;
  const _AdminOnly({required this.child});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator(color: _green)),
          );
        }
        if (snap.data?.data()?['role'] != 'admin') {
          return Scaffold(
            appBar: AppBar(title: const Text('Purchases')),
            body: const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Only an admin can open this screen.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16),
                ),
              ),
            ),
          );
        }
        return child;
      },
    );
  }
}

// ============================================================
// PURCHASES LIST SCREEN
// ============================================================

class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({super.key});

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openNewPurchase() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NewPurchaseScreen()),
    );
  }

  void _details(Map<String, dynamic> purchase) {
    final items = _itemsOf(purchase);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text((purchase['purchaseNumber'] ?? 'Purchase').toString()),
        content: SizedBox(
          width: 450,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Supplier: ${purchase['supplierName'] ?? 'Unknown'}'),
                const SizedBox(height: 5),
                Text('Date: ${_date(purchase['createdAt'])}'),
                const Divider(height: 25),
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${item['productName'] ?? 'Product'}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${_qtyText(_n(item['quantity']))} x ${_m(_n(item['unitCost']))}',
                                style: const TextStyle(
                                  color: Colors.grey,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          _m(_n(item['quantity']) * _n(item['unitCost'])),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 25),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Total amount',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    Text(
                      _m(_n(purchase['total'])),
                      style: const TextStyle(
                        color: _green,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                if (_n(purchase['remainingBalance']) > 0) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Still unpaid',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                      Text(
                        _m(_n(purchase['remainingBalance'])),
                        style: const TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _purchaseCard(Map<String, dynamic> purchase) {
    final items = _itemsOf(purchase);
    final total = _n(purchase['total']);
    final unpaid = _n(purchase['remainingBalance']);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _details(purchase),
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Row(
              children: [
                Container(
                  height: 48,
                  width: 48,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5EC),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.shopping_bag_outlined, color: _green),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${purchase['purchaseNumber'] ?? 'Purchase'}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${purchase['supplierName'] ?? 'Unknown supplier'}',
                        style: const TextStyle(
                          color: Colors.black87,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${_date(purchase['createdAt'])}  •  ${items.length} product${items.length == 1 ? '' : 's'}',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _m(total),
                      style: const TextStyle(
                        fontSize: 16,
                        color: _green,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (unpaid > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFE5E5),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Unpaid ${_m(unpaid)}',
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    else
                      const Icon(Icons.chevron_right, color: Colors.grey),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _AdminOnly(child: _page());

  Widget _page() {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Purchases',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openNewPurchase,
        icon: const Icon(Icons.add),
        label: const Text('New purchase'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('purchases')
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text('Could not load purchases: ${snapshot.error}'),
              ),
            );
          }

          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: _green),
            );
          }

          final allPurchases = snapshot.data!.docs
              .map((doc) => doc.data())
              .toList();

          final search = _search.text.trim().toLowerCase();

          final purchases = allPurchases.where((purchase) {
            final number = '${purchase['purchaseNumber'] ?? ''}'.toLowerCase();
            final supplier = '${purchase['supplierName'] ?? ''}'.toLowerCase();

            return number.contains(search) || supplier.contains(search);
          }).toList();

          final totalAmount = allPurchases.fold<double>(
            0,
            (total, purchase) => total + _n(purchase['total']),
          );
          final unpaidAmount = allPurchases.fold<double>(
            0,
            (total, purchase) => total + _n(purchase['remainingBalance']),
          );

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1050),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 100),
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Purchase management',
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 5),
                            Text(
                              'Manage suppliers, stock purchases and costs.',
                              style: TextStyle(
                                color: Colors.grey,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (MediaQuery.of(context).size.width > 600)
                        ElevatedButton.icon(
                          onPressed: _openNewPurchase,
                          icon: const Icon(Icons.add),
                          label: const Text('New purchase'),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 50),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 15,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // SUMMARY
                  Row(
                    children: [
                      _summaryCard(
                        title: 'Purchases',
                        value: '${allPurchases.length}',
                        icon: Icons.shopping_bag_outlined,
                        color: _green,
                      ),
                      const SizedBox(width: 10),
                      _summaryCard(
                        title: 'Total spent',
                        value: _m(totalAmount),
                        icon: Icons.payments_outlined,
                        color: Colors.blue,
                      ),
                      const SizedBox(width: 10),
                      _summaryCard(
                        title: 'Unpaid',
                        value: _m(unpaidAmount),
                        icon: Icons.hourglass_bottom,
                        color: unpaidAmount > 0 ? Colors.red : Colors.teal,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // SEARCH
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search supplier or purchase number...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                _search.clear();
                                setState(() {});
                              },
                              icon: const Icon(Icons.close),
                            ),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Purchase history',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${purchases.length} records',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (allPurchases.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 45,
                        horizontal: 20,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.inventory_2_outlined,
                            size: 55,
                            color: Colors.grey,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No purchases yet',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Create your first purchase to update stock.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 17),
                          ElevatedButton.icon(
                            onPressed: _openNewPurchase,
                            icon: const Icon(Icons.add),
                            label: const Text('Create purchase'),
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(190, 50),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (purchases.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(30),
                      child: Center(
                        child: Text('No matching purchases found.'),
                      ),
                    )
                  else
                    ...purchases.map(_purchaseCard),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ============================================================
// PURCHASE ITEM MODEL
// ============================================================

class _Item {
  final String productId;
  final String name;
  final String imageUrl;
  final double cost; // locked: comes from the product, not editable here
  int qty;

  _Item({
    required this.productId,
    required this.name,
    required this.imageUrl,
    required this.cost,
    required this.qty,
  });

  double get total => qty * cost;
}

// ============================================================
// PRODUCT PICKER (bottom sheet with search)
// ============================================================

class _ProductPicker extends StatefulWidget {
  final Map<String, Map<String, dynamic>> products;
  final int Function(String id) countOf;
  final void Function(String id) onAdd;

  const _ProductPicker({
    required this.products,
    required this.countOf,
    required this.onAdd,
  });

  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final entries = widget.products.entries.where((e) {
      final p = e.value;
      return '${p['name']} ${p['sku']}'.toLowerCase().contains(_search);
    }).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.75,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 10, 4),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Add products',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text(
                        'Done',
                        style: TextStyle(
                          color: _green,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                child: TextField(
                  onChanged: (v) =>
                      setState(() => _search = v.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Search by name or SKU',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: const Color(0xFFF3F7F4),
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: entries.isEmpty
                    ? const Center(child: Text('No products found'))
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: entries.length,
                        itemBuilder: (context, i) {
                          final id = entries[i].key;
                          final p = entries[i].value;
                          final count = widget.countOf(id);

                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              widget.onAdd(id);
                              setState(() {});
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 8,
                              ),
                              child: Row(
                                children: [
                                  ProductImage(
                                    url: (p['imageUrl'] ?? '').toString(),
                                    size: 50,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          (p['name'] ?? '').toString(),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          'Cost ${_m(_n(p['purchasePrice']))}  •  In stock ${_qtyText(_n(p['quantity']))}',
                                          style: const TextStyle(
                                            color: Colors.grey,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (count > 0)
                                    Container(
                                      margin: const EdgeInsets.only(right: 6),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE8F5EC),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        'x$count',
                                        style: const TextStyle(
                                          color: _green,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  const Icon(
                                    Icons.add_circle,
                                    color: _green,
                                    size: 28,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// NEW PURCHASE SCREEN
// ============================================================

class NewPurchaseScreen extends StatefulWidget {
  final String? initialProductId;

  const NewPurchaseScreen({super.key, this.initialProductId});

  @override
  State<NewPurchaseScreen> createState() => _NewPurchaseScreenState();
}

class _NewPurchaseScreenState extends State<NewPurchaseScreen> {
  final _notes = TextEditingController();
  final _discountController = TextEditingController(text: '0');
  final _taxController = TextEditingController(text: '0');
  final _additionalCostController = TextEditingController(text: '0');
  final _amountPaidController = TextEditingController(text: '0');

  Map<String, String> _suppliers = {};
  Map<String, Map<String, dynamic>> _products = {};

  bool _loaded = false;
  bool _saving = false;

  String? _supplierId;
  String _error = '';
  final String _status = 'Received';
  final String _paymentMethod = 'Cash';
  final DateTime _purchaseDate = DateTime.now();

  // Created once, so the same purchase can never be saved twice.
  final String _purchaseId = FirebaseFirestore.instance
      .collection('purchases')
      .doc()
      .id;

  final List<_Item> _items = [];

  double get _subtotal => _items.fold(0.0, (total, item) => total + item.total);
  int get _units => _items.fold(0, (total, item) => total + item.qty);
  double get _discount => _n(_discountController.text);
  double get _tax => _n(_taxController.text);
  double get _additionalCost => _n(_additionalCostController.text);
  double get _amountPaid => _n(_amountPaidController.text);
  double get _total => max(0.0, _subtotal - _discount + _tax + _additionalCost);
  double get _balance => max(0.0, _total - _amountPaid);

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final db = FirebaseFirestore.instance;

      final results = await Future.wait([
        db.collection('suppliers').orderBy('name').get(),
        db.collection('products').orderBy('name').get(),
      ]);

      if (!mounted) return;

      setState(() {
        _suppliers = {
          for (final doc in results[0].docs)
            doc.id: (doc.data()['name'] ?? '').toString(),
        };

        _products = {for (final doc in results[1].docs) doc.id: doc.data()};

        final initial = widget.initialProductId;
        if (initial != null && _products.containsKey(initial)) {
          _addToList(initial);
        }

        _loaded = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load suppliers/products: ${cleanError(e)}';
        _loaded = true;
      });
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    _discountController.dispose();
    _taxController.dispose();
    _additionalCostController.dispose();
    _amountPaidController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------- ORDER ITEMS

  // Adds 1 unit. If the product is already in the order, qty goes up by 1.
  void _addToList(String id) {
    final product = _products[id];
    if (product == null) return;

    final existing = _items.where((i) => i.productId == id);
    if (existing.isNotEmpty) {
      existing.first.qty += 1;
    } else {
      _items.add(
        _Item(
          productId: id,
          name: (product['name'] ?? 'Product').toString(),
          imageUrl: (product['imageUrl'] ?? '').toString(),
          cost: _n(product['purchasePrice']),
          qty: 1,
        ),
      );
    }
  }

  void _addProduct(String id) {
    setState(() {
      _addToList(id);
      _error = '';
    });
  }

  void _changeQty(_Item item, int delta) {
    final q = item.qty + delta;
    if (q < 1) return;
    setState(() => item.qty = q);
  }

  Future<void> _typeQty(_Item item) async {
    final c = TextEditingController(text: '${item.qty}');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(item.name),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: _decoration('Quantity'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final q = int.tryParse(c.text.trim());
              if (q == null || q < 1) return;
              setState(() => item.qty = q);
              Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(minimumSize: const Size(100, 44)),
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  void _openPicker() {
    if (_products.isEmpty) {
      setState(() => _error = 'No products found. Add products first.');
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _ProductPicker(
        products: _products,
        countOf: (id) {
          final m = _items.where((i) => i.productId == id);
          return m.isEmpty ? 0 : m.first.qty;
        },
        onAdd: _addProduct,
      ),
    );
  }

  // ------------------------------------------------------------------ UI

  InputDecoration _decoration(String label, {String? hint, IconData? icon}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon == null ? null : Icon(icon),
      filled: true,
      fillColor: const Color(0xFFF9FBF9),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _green, width: 1.5),
      ),
    );
  }

  Widget _sectionTitle(String number, String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        children: [
          Container(
            height: 34,
            width: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFE8F5EC),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              number,
              style: const TextStyle(
                color: _green,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _totalLine(String label, double value, {bool emphasized = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: emphasized ? FontWeight.bold : FontWeight.w500,
                color: emphasized ? _green : Colors.black87,
              ),
            ),
          ),
          Text(
            _m(value),
            style: TextStyle(
              fontWeight: emphasized ? FontWeight.bold : FontWeight.w600,
              color: emphasized ? _green : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _panel({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: child,
    );
  }

  Widget _stepper(_Item item) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF1F6F2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: (!_saving && item.qty > 1)
                ? () => _changeQty(item, -1)
                : null,
            icon: const Icon(Icons.remove),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: _saving ? null : () => _typeQty(item),
            child: SizedBox(
              width: 54,
              height: 40,
              child: Center(
                child: Text(
                  '${item.qty}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: !_saving ? () => _changeQty(item, 1) : null,
            icon: const Icon(Icons.add, color: _green),
          ),
        ],
      ),
    );
  }

  Widget _orderItem(_Item item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Row(
            children: [
              ProductImage(url: item.imageUrl, size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.lock_outline,
                          size: 13,
                          color: Colors.grey,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Unit cost ${_m(item.cost)}',
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove product',
                onPressed: _saving
                    ? null
                    : () => setState(() => _items.remove(item)),
                icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _stepper(item),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${item.qty} x ${_m(item.cost)}',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  Text(
                    _m(item.total),
                    style: const TextStyle(
                      color: _green,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _orderSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton.icon(
            onPressed: _saving ? null : _openPicker,
            icon: const Icon(Icons.add),
            label: const Text('Add product'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _green,
              backgroundColor: Colors.white,
              side: const BorderSide(color: _green),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_items.isEmpty)
          _panel(
            child: const Column(
              children: [
                Icon(
                  Icons.shopping_cart_outlined,
                  size: 42,
                  color: Colors.grey,
                ),
                SizedBox(height: 10),
                Text(
                  'Your order is empty',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 5),
                Text(
                  'Tap "Add product" and choose what you received.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          )
        else ...[
          ..._items.map(_orderItem),
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 2),
            child: Text(
              'Tap the quantity number to type an exact amount. Unit cost is set in Products.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _save() async {
    if (_saving) return;

    if (_supplierId == null) {
      setState(() => _error = 'Please select a supplier.');
      return;
    }

    if (_items.isEmpty) {
      setState(() => _error = 'Please add at least one product.');
      return;
    }

    setState(() {
      _saving = true;
      _error = '';
    });

    try {
      final db = FirebaseFirestore.instance;
      final user = FirebaseAuth.instance.currentUser;
      final uid = user?.uid ?? 'unknown';

      final supplierId = _supplierId!;
      final supplierName = _suppliers[supplierId] ?? '';

      final items = List<_Item>.from(_items);
      final subtotal = _subtotal;
      final discount = _discount;
      final tax = _tax;
      final additionalCost = _additionalCost;
      final total = _total;
      final amountPaid = _amountPaid;
      final remainingBalance = _balance;
      final notes = _notes.text.trim();
      final now = DateTime.now();
      final dateKey = '${now.year}-${_two(now.month)}-${_two(now.day)}';

      await db.runTransaction<String>((tx) async {
        final purchaseRef = db.collection('purchases').doc(_purchaseId);
        final counterRef = db.collection('counters').doc('purchase');
        final supplierRef = db.collection('suppliers').doc(supplierId);

        // 1. READ everything first
        final purchaseSnap = await tx.get(purchaseRef);
        if (purchaseSnap.exists) {
          throw Exception('This purchase was already saved.');
        }
        final counterSnap = await tx.get(counterRef);
        final supplierSnap = await tx.get(supplierRef);
        if (!supplierSnap.exists) {
          throw Exception('Supplier no longer exists.');
        }

        final productSnaps = <DocumentSnapshot<Map<String, dynamic>>>[];
        for (final item in items) {
          final snap = await tx.get(
            db.collection('products').doc(item.productId),
          );
          if (!snap.exists) {
            throw Exception('Product "${item.name}" no longer exists.');
          }
          productSnaps.add(snap);
        }

        final next =
            (counterSnap.exists
                ? _n(counterSnap.data()?['value']).toInt()
                : 0) +
            1;
        final number = 'PUR-${next.toString().padLeft(6, '0')}';

        // 2. WRITE everything (all together, or nothing)
        tx.set(counterRef, {'value': next});

        final supplierData = supplierSnap.data() ?? {};
        tx.update(supplierRef, {
          'totalPurchased': _n(supplierData['totalPurchased']) + total,
          'outstandingBalance':
              _n(supplierData['outstandingBalance']) + remainingBalance,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        for (int i = 0; i < items.length; i++) {
          final item = items[i];
          final p = productSnaps[i].data() ?? {};

          final prev = _n(p['quantity']).toInt();
          final oldCost = _n(p['purchasePrice']);
          final newStock = prev + item.qty;

          // weighted average cost (stays the same when the cost is unchanged)
          final avg = ((prev * oldCost) + (item.qty * item.cost)) / newStock;
          final newCost = double.parse(avg.toStringAsFixed(4));

          tx.update(productSnaps[i].reference, {
            'quantity': newStock,
            'purchasePrice': newCost,
            'updatedAt': FieldValue.serverTimestamp(),
          });

          tx.set(db.collection('stock_movements').doc(), {
            'productId': item.productId,
            'productName': item.name,
            'type': 'purchase',
            'change': item.qty,
            'previousStock': prev,
            'newStock': newStock,
            'reference': number,
            'referenceId': _purchaseId,
            'note': '$number from $supplierName',
            'userId': uid,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }

        tx.set(purchaseRef, {
          'purchaseNumber': number,
          'supplierId': supplierId,
          'supplierName': supplierName,
          'items': [
            for (final item in items)
              {
                'productId': item.productId,
                'productName': item.name,
                'quantity': item.qty,
                'unitCost': item.cost,
                'total': item.total,
              },
          ],
          'subtotal': subtotal,
          'discount': discount,
          'tax': tax,
          'additionalCost': additionalCost,
          'total': total,
          'amountPaid': amountPaid,
          'remainingBalance': remainingBalance,
          'paymentMethod': _paymentMethod,
          'status': _status,
          'purchaseDate': Timestamp.fromDate(_purchaseDate),
          'notes': notes,
          'createdBy': uid,
          'createdByEmail': user?.email ?? '',
          'dateKey': dateKey,
          'createdAt': FieldValue.serverTimestamp(),
        });

        return number;
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Purchase saved successfully. Stock updated.'),
        ),
      );

      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _saving = false;
        _error = 'Could not save purchase: ${cleanError(e)}';
      });
    }
  }

  @override
  Widget build(BuildContext context) => _AdminOnly(child: _page());

  Widget _page() {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'New purchase',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator(color: _green))
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 850),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 25),
                  children: [
                    const Text(
                      'Create purchase',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      'Record products received from your supplier.',
                      style: TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 24),

                    // SUPPLIER
                    _sectionTitle(
                      '1',
                      'Supplier',
                      'Who did you buy these products from?',
                    ),
                    _panel(
                      child: DropdownButtonFormField<String>(
                        initialValue: _supplierId,
                        isExpanded: true,
                        decoration: _decoration(
                          'Select supplier',
                          icon: Icons.business_outlined,
                        ),
                        items: _suppliers.entries.map((entry) {
                          return DropdownMenuItem<String>(
                            value: entry.key,
                            child: Text(entry.value),
                          );
                        }).toList(),
                        onChanged: (value) {
                          setState(() {
                            _supplierId = value;
                            _error = '';
                          });
                        },
                      ),
                    ),

                    if (_suppliers.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Text(
                          'No suppliers found. Add a supplier before creating a purchase.',
                          style: TextStyle(color: Colors.orange),
                        ),
                      ),

                    const SizedBox(height: 25),

                    // ORDER ITEMS
                    _sectionTitle(
                      '2',
                      'Order items',
                      '${_items.length} product${_items.length == 1 ? '' : 's'}  •  $_units unit${_units == 1 ? '' : 's'}',
                    ),
                    _orderSection(),

                    const SizedBox(height: 25),

                    // TOTALS
                    _sectionTitle(
                      '3',
                      'Payment and totals',
                      'Review discounts, tax, costs and amount paid.',
                    ),
                    _panel(
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _discountController,
                                  onChanged: (_) => setState(() {}),
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: _decoration('Discount'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextField(
                                  controller: _taxController,
                                  onChanged: (_) => setState(() {}),
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: _decoration('Tax'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _additionalCostController,
                                  onChanged: (_) => setState(() {}),
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: _decoration('Additional cost'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextField(
                                  controller: _amountPaidController,
                                  onChanged: (_) => setState(() {}),
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: _decoration('Amount paid'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          _totalLine('Subtotal', _subtotal),
                          _totalLine(
                            'Discount',
                            _discount == 0 ? 0 : -_discount,
                          ),
                          _totalLine('Tax', _tax),
                          _totalLine('Additional costs', _additionalCost),
                          const Divider(),
                          _totalLine('Grand total', _total, emphasized: true),
                          _totalLine('Remaining balance', _balance),
                        ],
                      ),
                    ),

                    const SizedBox(height: 22),

                    // NOTES
                    _sectionTitle(
                      '4',
                      'Additional information',
                      'Add an optional note for this purchase.',
                    ),
                    _panel(
                      child: TextField(
                        controller: _notes,
                        maxLines: 3,
                        decoration: _decoration(
                          'Purchase notes',
                          hint: 'Invoice number, delivery details, etc.',
                          icon: Icons.notes_outlined,
                        ),
                      ),
                    ),

                    if (_error.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEEEE),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, color: Colors.red),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                _error,
                                style: const TextStyle(color: Colors.red),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ),

      // TOTAL AND SAVE
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 13, 18, 13),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: _border)),
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 850),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Purchase total  •  $_units unit${_units == 1 ? '' : 's'}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _m(_total),
                          style: const TextStyle(
                            fontSize: 22,
                            color: _green,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 49,
                    child: ElevatedButton.icon(
                      onPressed: (_saving || !_loaded) ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              height: 17,
                              width: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.save_outlined),
                      label: Text(_saving ? 'Saving...' : 'Save purchase'),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(160, 49),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
