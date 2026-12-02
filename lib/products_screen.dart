// FILE: lib/products_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'common_widgets.dart';
import 'inventory_service.dart';
import 'purchases_screen.dart';

const _green = Color(0xFF0F8A3C);
const _greenLight = Color(0xFF18A049);

double _n(dynamic v) => v is num ? v.toDouble() : 0.0;
String _m(dynamic v) => _n(v).toStringAsFixed(2);
String _err(Object e) => e.toString().replaceFirst('Exception: ', '');

// label, text color, background color
(String, Color, Color) _status(int qty, int min) {
  if (qty <= 0) {
    return ('Out of Stock', const Color(0xFFD32F2F), const Color(0xFFFDE7E7));
  }
  if (qty <= min) {
    return ('Low Stock', const Color(0xFFE08A00), const Color(0xFFFFF1D6));
  }
  return ('In Stock', const Color(0xFF1E8E3E), const Color(0xFFDDF1E3));
}

// ------------------------------------------------------------ LIST SCREEN

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  String _search = '';
  String? _catId; // null = All

  // Only admins can add, edit and delete products.
  bool _isAdmin = false;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _roleSub;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      _roleSub = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots()
          .listen((snap) {
            final admin = snap.data()?['role'] == 'admin';
            if (mounted && admin != _isAdmin) {
              setState(() => _isAdmin = admin);
            }
          });
    }
  }

  @override
  void dispose() {
    _roleSub?.cancel();
    super.dispose();
  }

  void _openForm([DocumentSnapshot<Map<String, dynamic>>? product]) {
    if (!_isAdmin) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProductForm(product: product)),
    );
  }

  void _purchase(String productId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NewPurchaseScreen(initialProductId: productId),
      ),
    );
  }

  Future<void> _delete(DocumentSnapshot<Map<String, dynamic>> d) async {
    if (!_isAdmin) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete product?'),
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
      await InventoryService().deleteProduct(d.id);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not delete: ${_err(e)}')));
    }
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
            'Products',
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

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: _green,
        backgroundColor: Colors.white,
        labelStyle: TextStyle(
          color: selected ? Colors.white : Colors.black87,
          fontWeight: FontWeight.w600,
        ),
        onSelected: (_) => onTap(),
      ),
    );
  }

  Widget _chips() {
    return SizedBox(
      height: 44,
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('categories')
            .orderBy('name')
            .snapshots(),
        builder: (context, snap) {
          final cats = snap.data?.docs ?? [];
          return ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _chip('All', _catId == null, () => setState(() => _catId = null)),
              for (final c in cats)
                _chip(
                  (c.data()['name'] ?? '').toString(),
                  _catId == c.id,
                  () => setState(() => _catId = c.id),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _card(DocumentSnapshot<Map<String, dynamic>> d) {
    final p = d.data()!;
    final qty = _n(p['quantity']).toInt();
    final min = _n(p['minStock']).toInt();
    final (label, fg, bg) = _status(qty, min);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          ProductImage(url: (p['imageUrl'] ?? '').toString(), size: 58),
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
                const SizedBox(height: 2),
                Text(
                  '${p['sku'] ?? ''} • ${p['categoryName'] ?? ''}',
                  style: const TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_m(p['sellingPrice'])}  •  Stock $qty',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _green,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: fg,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'purchase') _purchase(d.id);
                  if (v == 'edit') _openForm(d);
                  if (v == 'delete') _delete(d);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'purchase',
                    child: Text('Purchase'),
                  ),
                  if (_isAdmin)
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  if (_isAdmin)
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: _isAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _openForm(),
              backgroundColor: _green,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Add Product'),
            )
          : null,
      body: Column(
        children: [
          _header(),
          const SizedBox(height: 12),
          _chips(),
          const SizedBox(height: 6),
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

                final docs = snap.data!.docs.where((d) {
                  final p = d.data();
                  if (_catId != null && p['categoryId'] != _catId) {
                    return false;
                  }
                  final text = '${p['name']} ${p['sku']} ${p['categoryName']}'
                      .toLowerCase();
                  return text.contains(_search);
                }).toList();

                if (docs.isEmpty) {
                  return const Center(child: Text('No products found'));
                }

                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 90),
                  itemCount: docs.length,
                  itemBuilder: (context, i) => _card(docs[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ FORM PAGE

class ProductForm extends StatefulWidget {
  final DocumentSnapshot<Map<String, dynamic>>? product;
  const ProductForm({super.key, this.product});

  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  final _name = TextEditingController();
  final _sku = TextEditingController();
  final _buy = TextEditingController();
  final _sell = TextEditingController();
  final _opening = TextEditingController(text: '0');
  final _min = TextEditingController(text: '5');
  final _image = TextEditingController();

  Map<String, String> _cats = {};
  bool _catsLoaded = false;
  String? _categoryId;
  String _error = '';
  bool _saving = false;

  bool get _isEdit => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product?.data();
    if (p != null) {
      _name.text = (p['name'] ?? '').toString();
      _sku.text = (p['sku'] ?? '').toString();
      _buy.text = (p['purchasePrice'] ?? '').toString();
      _sell.text = (p['sellingPrice'] ?? '').toString();
      _min.text = (p['minStock'] ?? '0').toString();
      _image.text = (p['imageUrl'] ?? '').toString();
      _categoryId = p['categoryId']?.toString();
    }

    FirebaseFirestore.instance
        .collection('categories')
        .orderBy('name')
        .get()
        .then((snap) {
          if (!mounted) return;
          setState(() {
            _cats = {
              for (final d in snap.docs)
                d.id: (d.data()['name'] ?? '').toString(),
            };
            _catsLoaded = true;
            if (!_cats.containsKey(_categoryId)) _categoryId = null;
          });
        });
  }

  @override
  void dispose() {
    _name.dispose();
    _sku.dispose();
    _buy.dispose();
    _sell.dispose();
    _opening.dispose();
    _min.dispose();
    _image.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final sku = _sku.text.trim();
    final img = _image.text.trim();
    final buy = double.tryParse(_buy.text.trim());
    final sell = double.tryParse(_sell.text.trim());
    final min = int.tryParse(_min.text.trim());
    final int? opening = _isEdit ? 0 : int.tryParse(_opening.text.trim());

    if (name.isEmpty || sku.isEmpty) {
      setState(() => _error = 'Name and SKU are required');
      return;
    }
    if (_categoryId == null) {
      setState(() => _error = 'Choose a category (create one first if empty)');
      return;
    }
    if (buy == null ||
        sell == null ||
        min == null ||
        opening == null ||
        buy < 0 ||
        sell < 0 ||
        min < 0 ||
        opening < 0) {
      setState(() => _error = 'Check the numbers');
      return;
    }
    if (img.isNotEmpty && !img.startsWith('http')) {
      setState(() => _error = 'Image link must start with http');
      return;
    }

    setState(() {
      _saving = true;
      _error = '';
    });

    try {
      final svc = InventoryService();
      if (_isEdit) {
        await svc.updateProduct(
          id: widget.product!.id,
          name: name,
          sku: sku,
          categoryId: _categoryId!,
          categoryName: _cats[_categoryId]!,
          purchasePrice: buy,
          sellingPrice: sell,
          minStock: min,
          imageUrl: img,
        );
      } else {
        await svc.createProduct(
          name: name,
          sku: sku,
          categoryId: _categoryId!,
          categoryName: _cats[_categoryId]!,
          purchasePrice: buy,
          sellingPrice: sell,
          openingStock: opening,
          minStock: min,
          imageUrl: img,
        );
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _err(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit Product' : 'Add Product')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    ProductImage(url: _image.text.trim(), size: 110),
                    gap,
                    TextField(
                      controller: _image,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Image link (optional)',
                        hintText: 'https://...',
                      ),
                    ),
                  ],
                ),
              ),
              gap,
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    TextField(
                      controller: _name,
                      decoration: const InputDecoration(
                        labelText: 'Product Name',
                      ),
                    ),
                    gap,
                    TextField(
                      controller: _sku,
                      decoration: const InputDecoration(
                        labelText: 'SKU (unique)',
                      ),
                    ),
                    gap,
                    DropdownButtonFormField<String>(
                      value: _categoryId,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: _cats.entries
                          .map(
                            (e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _categoryId = v),
                    ),
                    if (_catsLoaded && _cats.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text(
                          'No categories yet. Create one in More > Categories first.',
                          style: TextStyle(color: Colors.orange),
                        ),
                      ),
                    gap,
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _buy,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Purchase Price',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _sell,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Selling Price',
                            ),
                          ),
                        ),
                      ],
                    ),
                    gap,
                    Row(
                      children: [
                        if (!_isEdit) ...[
                          Expanded(
                            child: TextField(
                              controller: _opening,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Stock Quantity',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: TextField(
                            controller: _min,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Min Stock Level',
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_error.isNotEmpty) ...[
                      gap,
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _error,
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 90),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: ElevatedButton(
            onPressed: _saving ? null : _save,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            child: Text(_saving ? 'Saving...' : 'Save Product'),
          ),
        ),
      ),
    );
  }
}
