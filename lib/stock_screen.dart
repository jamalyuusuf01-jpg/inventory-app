import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'common_widgets.dart';
import 'inventory_service.dart';

const _green = Color(0xFF0F8A3C);
const _greenLight = Color(0xFF18A049);

double _n(dynamic v) => v is num ? v.toDouble() : 0.0;
String _m(double v) => v.toStringAsFixed(2);
String _two(int n) => n.toString().padLeft(2, '0');
String _when(DateTime? d) => d == null
    ? ''
    : '${d.year}-${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}';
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

// ------------------------------------------------------------ SCREEN

class StockScreen extends StatelessWidget {
  const StockScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Stock Management'),
          bottom: const TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(text: 'Stock levels'),
              Tab(text: 'History'),
            ],
          ),
        ),
        body: const TabBarView(children: [_StockTab(), _HistoryTab()]),
      ),
    );
  }
}

// ------------------------------------------------------------ STOCK TAB

class _StockTab extends StatefulWidget {
  const _StockTab();

  @override
  State<_StockTab> createState() => _StockTabState();
}

class _StockTabState extends State<_StockTab> {
  String _filter = 'All';
  String _search = '';

  Widget _stat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(label, style: const TextStyle(color: Colors.white70)),
      ],
    );
  }

  Widget _chip(String label) {
    final selected = _filter == label;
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
        onSelected: (_) => setState(() => _filter = label),
      ),
    );
  }

  Widget _summary(double value, int count, int units, int low, int out) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_green, _greenLight],
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Total Stock Value',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 4),
          Text(
            _m(value),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _stat('Products', '$count'),
              _stat('Units', '$units'),
              _stat('Low', '$low'),
              _stat('Out', '$out'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _card(
    DocumentSnapshot<Map<String, dynamic>> d,
    Map<String, dynamic> p,
    int qty,
    int min,
  ) {
    final (label, fg, bg) = _status(qty, min);
    final cost = _n(p['purchasePrice']);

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
                  'Stock: $qty  •  Min $min',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _green,
                  ),
                ),
                Text(
                  'SKU ${p['sku'] ?? ''}  •  Value ${_m(qty * cost)}',
                  style: const TextStyle(color: Colors.grey),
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
              TextButton(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => _AdjustDialog(
                    productId: d.id,
                    name: (p['name'] ?? '').toString(),
                  ),
                ),
                child: const Text('Adjust'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('products')
          .orderBy('name')
          .snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snap.data!.docs;

        double value = 0;
        int units = 0, low = 0, out = 0;
        for (final d in docs) {
          final p = d.data();
          final q = _n(p['quantity']).toInt();
          final m = _n(p['minStock']).toInt();
          value += q * _n(p['purchasePrice']);
          units += q;
          if (q <= 0) {
            out++;
          } else if (q <= m) {
            low++;
          }
        }

        final shown = docs.where((d) {
          final p = d.data();
          final q = _n(p['quantity']).toInt();
          final m = _n(p['minStock']).toInt();
          final okFilter = switch (_filter) {
            'In Stock' => q > m,
            'Low Stock' => q > 0 && q <= m,
            'Out of Stock' => q <= 0,
            _ => true,
          };
          if (!okFilter) return false;
          final text = '${p['name']} ${p['sku']}'.toLowerCase();
          return text.contains(_search);
        }).toList();

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: shown.length + 2,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Column(
                    children: [
                      _summary(value, docs.length, units, low, out),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: TextField(
                          onChanged: (v) =>
                              setState(() => _search = v.toLowerCase()),
                          decoration: const InputDecoration(
                            hintText: 'Search by name or SKU',
                            prefixIcon: Icon(Icons.search),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 44,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: [
                            _chip('All'),
                            _chip('In Stock'),
                            _chip('Low Stock'),
                            _chip('Out of Stock'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                  );
                }
                if (shown.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text('No products found')),
                  );
                }
                if (i == shown.length + 1) return const SizedBox.shrink();

                final d = shown[i - 1];
                final p = d.data();
                return _card(
                  d,
                  p,
                  _n(p['quantity']).toInt(),
                  _n(p['minStock']).toInt(),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------ ADJUST

class _AdjustDialog extends StatefulWidget {
  final String productId;
  final String name;
  const _AdjustDialog({required this.productId, required this.name});

  @override
  State<_AdjustDialog> createState() => _AdjustDialogState();
}

class _AdjustDialogState extends State<_AdjustDialog> {
  final _change = TextEditingController();
  final _reason = TextEditingController();
  String _error = '';
  bool _saving = false;

  @override
  void dispose() {
    _change.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final change = int.tryParse(_change.text.trim());
    if (change == null || change == 0) {
      setState(() => _error = 'Type a number like 5 or -3');
      return;
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final reason = _reason.text.trim();
      await InventoryService().adjustStock(
        productId: widget.productId,
        change: change,
        reason: reason.isEmpty ? 'Adjustment' : reason,
      );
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
    return AlertDialog(
      title: Text('Adjust ${widget.name}'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _change,
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              decoration: const InputDecoration(
                labelText: 'Change (+ add, - remove)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _reason,
              decoration: const InputDecoration(
                labelText: 'Reason (damaged, recount...)',
              ),
            ),
            if (_error.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(_error, style: const TextStyle(color: Colors.redAccent)),
            ],
          ],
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
          child: Text(_saving ? 'Saving...' : 'Confirm'),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------ HISTORY TAB

class _HistoryTab extends StatelessWidget {
  const _HistoryTab();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('stock_movements')
          .orderBy('createdAt', descending: true)
          .limit(100)
          .snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snap.data!.docs;
        if (docs.isEmpty) {
          return const Center(child: Text('No stock movements yet'));
        }

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: docs.length,
              itemBuilder: (context, i) {
                final m = docs[i].data();
                final change = _n(m['change']).toInt();
                final type = (m['type'] ?? '').toString();
                final when = (m['createdAt'] as Timestamp?)?.toDate();
                final detail = (m['reference'] ?? m['note'] ?? '').toString();
                final hasLevels =
                    m['previousStock'] != null && m['newStock'] != null;
                final color = type == 'adjustment'
                    ? Colors.orange
                    : (change > 0 ? Colors.green : Colors.red);

                return Container(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 52,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (m['productName'] ?? '').toString(),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              detail.isEmpty ? type : '$type • $detail',
                              style: const TextStyle(color: Colors.grey),
                            ),
                            Text(
                              _when(when),
                              style: const TextStyle(color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            change > 0 ? '+$change' : '$change',
                            style: TextStyle(
                              color: color,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                          if (hasLevels)
                            Text(
                              '${m['previousStock']} → ${m['newStock']}',
                              style: const TextStyle(color: Colors.grey),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
