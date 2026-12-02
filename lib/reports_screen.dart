// FILE: lib/reports_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'report_export.dart';

typedef _QS = QuerySnapshot<Map<String, dynamic>>;
typedef _Doc = QueryDocumentSnapshot<Map<String, dynamic>>;

// ------------------------------------------------------------ HELPERS

String _two(int n) => n.toString().padLeft(2, '0');
String _key(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

String _date(DateTime? d) =>
    d == null ? '' : '${_key(d)} ${_two(d.hour)}:${_two(d.minute)}';

double _n(dynamic v) => v is num ? v.toDouble() : 0.0;
String _money(dynamic v) => _n(v).toStringAsFixed(2);
String _err(Object e) => e.toString().replaceFirst('Exception: ', '');
List<dynamic> _list(dynamic v) => v is List ? v : const [];

String _short(double v) {
  if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
  if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}k';
  return v < 10 ? v.toStringAsFixed(1) : v.toStringAsFixed(0);
}

// The day of a sale or purchase as yyyy-mm-dd
String _dayKey(Map<String, dynamic> d) {
  final k = (d['dateKey'] ?? '').toString();
  if (k.length == 10) return k;
  final ts = d['createdAt'];
  if (ts is Timestamp) return _key(ts.toDate());
  return '';
}

int _millis(dynamic ts) => ts is Timestamp ? ts.millisecondsSinceEpoch : 0;

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _mon = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

class _Stats {
  double revenue = 0;
  double cogs = 0;
  double profit = 0;
  double discount = 0;
  double purchases = 0;
  int orders = 0;
  int items = 0;
}

// ------------------------------------------------------------ SCREEN

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _db = FirebaseFirestore.instance;
  String _mode = 'Monthly';
  DateTime _anchor = DateTime.now();
  bool _exporting = false;

  // ---- period

  bool Function(String) get _match {
    final y = _anchor.year;
    switch (_mode) {
      case 'Daily':
        final k = _key(_anchor);
        return (s) => s == k;
      case 'Monthly':
        final p = '$y-${_two(_anchor.month)}-';
        return (s) => s.startsWith(p);
      default:
        final p = '$y-';
        return (s) => s.startsWith(p);
    }
  }

  bool get _atLatest {
    final now = DateTime.now();
    switch (_mode) {
      case 'Daily':
        return !DateTime(
          _anchor.year,
          _anchor.month,
          _anchor.day,
        ).isBefore(DateTime(now.year, now.month, now.day));
      case 'Monthly':
        return _anchor.year * 12 + _anchor.month >= now.year * 12 + now.month;
      default:
        return _anchor.year >= now.year;
    }
  }

  void _shift(int dir) {
    setState(() {
      switch (_mode) {
        case 'Daily':
          _anchor = DateTime(_anchor.year, _anchor.month, _anchor.day + dir);
          break;
        case 'Monthly':
          _anchor = DateTime(_anchor.year, _anchor.month + dir, 1);
          break;
        default:
          _anchor = DateTime(_anchor.year + dir, 1, 1);
      }
    });
  }

  String get _label {
    switch (_mode) {
      case 'Daily':
        return _key(_anchor) == _key(DateTime.now())
            ? 'Today'
            : '${_two(_anchor.day)}/${_two(_anchor.month)}/${_anchor.year}';
      case 'Monthly':
        return '${_months[_anchor.month - 1]} ${_anchor.year}';
      default:
        return '${_anchor.year}';
    }
  }

  // Text used inside the downloaded files
  String get _periodText {
    switch (_mode) {
      case 'Daily':
        return '${_two(_anchor.day)}/${_two(_anchor.month)}/${_anchor.year}';
      case 'Monthly':
        return '${_months[_anchor.month - 1]} ${_anchor.year}';
      default:
        return '${_anchor.year}';
    }
  }

  String get _fileKey {
    switch (_mode) {
      case 'Daily':
        return _key(_anchor);
      case 'Monthly':
        return '${_anchor.year}-${_two(_anchor.month)}';
      default:
        return '${_anchor.year}';
    }
  }

  Future<void> _pickDay() async {
    if (_mode != 'Daily') return;
    final p = await showDatePicker(
      context: context,
      initialDate: _anchor,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (p != null) setState(() => _anchor = p);
  }

  // ---- download

  Future<List<String>> _shopLines() async {
    try {
      final s = await _db.collection('settings').doc('business').get();
      final d = s.data() ?? {};
      final lines = <String>[];
      for (final k in const ['name', 'address', 'phone']) {
        final v = (d[k] ?? '').toString().trim();
        if (v.isEmpty) continue;
        lines.add(k == 'phone' ? 'Tel: $v' : v);
      }
      return lines;
    } catch (_) {
      return [];
    }
  }

  Future<void> _download(
    String kind,
    ReportExport Function(List<String> shop) make,
  ) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final shop = await _shopLines();
      final data = make(shop);

      if (kind == 'pdf') {
        await exportPdf(data);
        messenger.showSnackBar(
          const SnackBar(content: Text('PDF report is ready')),
        );
      } else {
        final ok = exportExcel(data);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? 'Excel report downloaded'
                  : 'Excel download works in the web version for now',
            ),
          ),
        );
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not create the report: ${_err(e)}')),
      );
    }

    if (mounted) setState(() => _exporting = false);
  }

  Widget _downloadRow(ReportExport Function(List<String> shop) make) {
    final green = Theme.of(context).colorScheme.primary;
    final style = OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(50),
      foregroundColor: green,
      backgroundColor: Colors.white,
      side: BorderSide(color: green),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    );

    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _exporting ? null : () => _download('pdf', make),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(_exporting ? 'Please wait...' : 'Download PDF'),
            style: style,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _exporting ? null : () => _download('excel', make),
            icon: const Icon(Icons.table_chart_outlined),
            label: const Text('Download Excel'),
            style: style,
          ),
        ),
      ],
    );
  }

  // ---- widgets

  Widget _segmented() {
    final green = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final m in const ['Daily', 'Monthly', 'Yearly'])
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() {
                  _mode = m;
                  _anchor = DateTime.now();
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _mode == m ? green : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    m,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _mode == m ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _navigator() {
    return Row(
      children: [
        IconButton(
          onPressed: () => _shift(-1),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: TextButton.icon(
            onPressed: _mode == 'Daily' ? _pickDay : null,
            icon: _mode == 'Daily'
                ? const Icon(Icons.calendar_month, size: 20)
                : const SizedBox.shrink(),
            label: Text(
              _label,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Colors.black87,
              ),
            ),
          ),
        ),
        IconButton(
          onPressed: _atLatest ? null : () => _shift(1),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }

  Widget _tint(String label, String value, IconData icon, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: fg),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: Colors.black54, fontSize: 12),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pair(Widget a, Widget b) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: a),
          const SizedBox(width: 10),
          Expanded(child: b),
        ],
      ),
    );
  }

  Widget _whiteCard(Widget child) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }

  Widget _title(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _line(String title, String subtitle, String amount, String sub2) {
    return _whiteCard(
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(subtitle, style: const TextStyle(color: Colors.grey)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(amount, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(sub2, style: const TextStyle(color: Colors.grey)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kv(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.black54)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  // ---- content
  // isAdmin = true : all sales, purchases and inventory
  // isAdmin = false: only the signed-in user's own sales (no purchases or
  //                  inventory numbers)

  Widget _content(
    List<_Doc> sales,
    List<_Doc> purchases,
    List<_Doc> products,
    bool isAdmin,
  ) {
    final green = Theme.of(context).colorScheme.primary;
    final match = _match;

    // ---- totals for the chosen period
    final st = _Stats();
    final periodSales = <_Doc>[];
    final periodPurchases = <_Doc>[];
    final top = <String, Map<String, dynamic>>{};

    for (final s in sales) {
      final d = s.data();
      if (!match(_dayKey(d))) continue;
      periodSales.add(s);
      st.revenue += _n(d['total']);
      st.cogs += _n(d['cogs']);
      st.profit += _n(d['grossProfit']);
      st.discount += _n(d['discount']);
      st.orders++;

      for (final raw in _list(d['items'])) {
        if (raw is! Map) continue;
        final i = Map<String, dynamic>.from(raw);
        final id = (i['productId'] ?? i['name'] ?? '').toString();
        final line = _n(i['lineTotal']);
        final cost = _n(i['lineCost']);
        final q = _n(i['qty']).toInt();
        st.items += q;
        final m = top.putIfAbsent(
          id,
          () => {
            'name': (i['name'] ?? '').toString(),
            'qty': 0,
            'revenue': 0.0,
            'profit': 0.0,
          },
        );
        m['qty'] = (m['qty'] as int) + q;
        m['revenue'] = (m['revenue'] as double) + line;
        m['profit'] = (m['profit'] as double) + (line - cost);
      }
    }

    for (final u in purchases) {
      final d = u.data();
      if (!match(_dayKey(d))) continue;
      periodPurchases.add(u);
      st.purchases += _n(d['total']);
    }

    final margin = st.revenue > 0
        ? '${(st.profit / st.revenue * 100).toStringAsFixed(1)}%'
        : '-';

    // ---- chart buckets
    late List<double> values;
    late List<String> labels;
    late int step;
    late String subtitle;

    if (_mode == 'Daily') {
      values = List<double>.filled(24, 0.0);
      labels = [for (int h = 0; h < 24; h++) '$h'];
      step = 4;
      subtitle = 'By hour';
      for (final s in periodSales) {
        final d = s.data();
        final ts = d['createdAt'];
        if (ts is Timestamp) {
          values[ts.toDate().hour] += _n(d['total']);
        }
      }
    } else if (_mode == 'Monthly') {
      final days = DateTime(_anchor.year, _anchor.month + 1, 0).day;
      values = List<double>.filled(days, 0.0);
      labels = [for (int i = 1; i <= days; i++) '$i'];
      step = 5;
      subtitle = 'By day';
      for (final s in periodSales) {
        final d = s.data();
        final day = int.tryParse(_dayKey(d).substring(8, 10)) ?? 1;
        if (day >= 1 && day <= days) values[day - 1] += _n(d['total']);
      }
    } else {
      values = List<double>.filled(12, 0.0);
      labels = _mon;
      step = 1;
      subtitle = 'By month';
      for (final s in periodSales) {
        final d = s.data();
        final m = int.tryParse(_dayKey(d).substring(5, 7)) ?? 1;
        if (m >= 1 && m <= 12) values[m - 1] += _n(d['total']);
      }
    }

    // ---- best sellers
    final best = top.values.toList()
      ..sort((a, b) => (b['qty'] as int).compareTo(a['qty'] as int));
    final shown = best.take(5).toList();

    // ---- inventory valuation (now) - admin only
    double cost = 0, retail = 0;
    int units = 0;
    int lowCount = 0;
    for (final d in products) {
      final p = d.data();
      final q = _n(p['quantity']).toInt();
      final m = _n(p['minStock']).toInt();
      cost += q * _n(p['purchasePrice']);
      retail += q * _n(p['sellingPrice']);
      units += q;
      if (q <= m) lowCount++;
    }

    // ---- the data that goes into the downloaded PDF / Excel file
    ReportExport makeExport(List<String> shop) {
      final who = FirebaseAuth.instance.currentUser?.email ?? '';

      // Sales
      final saleRows = <List<Object>>[];
      int saleUnits = 0;
      for (final s in periodSales) {
        final d = s.data();
        final when = (d['createdAt'] as Timestamp?)?.toDate();
        int qty = 0;
        for (final raw in _list(d['items'])) {
          if (raw is Map) qty += _n(raw['qty']).toInt();
        }
        saleUnits += qty;
        saleRows.add(<Object>[
          (d['invoiceNumber'] ?? '').toString(),
          _date(when),
          qty,
          Amt(_n(d['discount'])),
          Amt(_n(d['total'])),
          Amt(_n(d['cogs'])),
          Amt(_n(d['grossProfit'])),
        ]);
      }
      if (saleRows.isNotEmpty) {
        saleRows.add(<Object>[
          'TOTAL',
          '',
          saleUnits,
          Amt(st.discount),
          Amt(st.revenue),
          Amt(st.cogs),
          Amt(st.profit),
        ]);
      }

      // Items sold
      final itemRows = <List<Object>>[];
      int itemQty = 0;
      double itemRevenue = 0, itemProfit = 0;
      for (final b in best) {
        itemQty += (b['qty'] as int);
        itemRevenue += (b['revenue'] as double);
        itemProfit += (b['profit'] as double);
        itemRows.add(<Object>[
          b['name'].toString(),
          (b['qty'] as int),
          Amt(b['revenue'] as double),
          Amt(b['profit'] as double),
        ]);
      }
      if (itemRows.isNotEmpty) {
        itemRows.add(<Object>[
          'TOTAL',
          itemQty,
          Amt(itemRevenue),
          Amt(itemProfit),
        ]);
      }

      // Purchases (purchases without payment details count as fully paid)
      final purchaseRows = <List<Object>>[];
      double pTotal = 0, pPaid = 0, pBalance = 0;
      for (final u in periodPurchases) {
        final d = u.data();
        final when = (d['createdAt'] as Timestamp?)?.toDate();
        final it = d['items'];
        final total = _n(d['total']);
        final balance = _n(d['remainingBalance']);
        final paid = d['amountPaid'] is num ? _n(d['amountPaid']) : total;
        pTotal += total;
        pPaid += paid;
        pBalance += balance;
        purchaseRows.add(<Object>[
          (d['purchaseNumber'] ?? '').toString(),
          (d['supplierName'] ?? '').toString(),
          _date(when),
          it is List ? it.length : 1,
          Amt(total),
          Amt(paid),
          Amt(balance),
        ]);
      }
      if (purchaseRows.isNotEmpty) {
        purchaseRows.add(<Object>[
          'TOTAL',
          '',
          '',
          '',
          Amt(pTotal),
          Amt(pPaid),
          Amt(pBalance),
        ]);
      }

      // Low stock (now)
      final lowDocs =
          products.where((d) {
            final p = d.data();
            return _n(p['quantity']) <= _n(p['minStock']);
          }).toList()..sort(
            (a, b) =>
                _n(a.data()['quantity']).compareTo(_n(b.data()['quantity'])),
          );
      final lowRows = <List<Object>>[];
      for (final d in lowDocs) {
        final p = d.data();
        final q = _n(p['quantity']).toInt();
        lowRows.add(<Object>[
          (p['name'] ?? '').toString(),
          (p['sku'] ?? '').toString(),
          (p['categoryName'] ?? '').toString(),
          q,
          _n(p['minStock']).toInt(),
          q <= 0 ? 'Out of stock' : 'Low stock',
        ]);
      }

      // Inventory (now)
      final sortedProducts = [...products]
        ..sort(
          (a, b) => (a.data()['name'] ?? '').toString().toLowerCase().compareTo(
            (b.data()['name'] ?? '').toString().toLowerCase(),
          ),
        );
      final inventoryRows = <List<Object>>[];
      for (final d in sortedProducts) {
        final p = d.data();
        final q = _n(p['quantity']).toInt();
        final c = _n(p['purchasePrice']);
        final sp = _n(p['sellingPrice']);
        inventoryRows.add(<Object>[
          (p['name'] ?? '').toString(),
          (p['sku'] ?? '').toString(),
          (p['categoryName'] ?? '').toString(),
          q,
          Amt(c),
          Amt(sp),
          Amt(q * c),
        ]);
      }
      if (inventoryRows.isNotEmpty) {
        inventoryRows.add(<Object>['TOTAL', '', '', units, '', '', Amt(cost)]);
      }

      return ReportExport(
        title: isAdmin
            ? '$_mode Sales Report'
            : '$_mode Sales Report (my sales)',
        period: _periodText,
        generated:
            'Generated ${_date(DateTime.now())}${who.isEmpty ? '' : ' by $who'}',
        fileName: 'sales-report-${_mode.toLowerCase()}-$_fileKey',
        shop: shop,
        summary: <List<Object>>[
          ['Sales revenue', Amt(st.revenue)],
          if (isAdmin) ['Purchases', Amt(st.purchases)],
          ['Gross profit', Amt(st.profit)],
          ['Profit margin', margin],
          ['Orders', st.orders],
          ['Items sold', st.items],
          ['Cost of goods sold', Amt(st.cogs)],
          ['Discounts given', Amt(st.discount)],
          if (isAdmin) ['Low-stock products (now)', lowCount],
          if (isAdmin) ['Units in stock (now)', units],
          if (isAdmin) ['Stock value at cost (now)', Amt(cost)],
          if (isAdmin) ['Stock value at selling price (now)', Amt(retail)],
        ],
        tables: <ReportTable>[
          ReportTable('Sales', [
            'Invoice',
            'Date',
            'Units',
            'Discount',
            'Total',
            'Cost',
            'Profit',
          ], saleRows),
          ReportTable('Items sold', [
            'Product',
            'Qty sold',
            'Revenue',
            'Profit',
          ], itemRows),
          if (isAdmin) ...[
            ReportTable('Purchases', [
              'Number',
              'Supplier',
              'Date',
              'Products',
              'Total',
              'Paid',
              'Balance',
            ], purchaseRows),
            ReportTable('Low stock', [
              'Product',
              'SKU',
              'Category',
              'Stock',
              'Min stock',
              'Status',
            ], lowRows),
            ReportTable('Inventory', [
              'Product',
              'SKU',
              'Category',
              'Stock',
              'Unit cost',
              'Selling price',
              'Value at cost',
            ], inventoryRows),
          ],
        ],
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!isAdmin) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFDDF1E3),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.person_outline, color: Color(0xFF0F8A3C)),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'You are seeing your own sales only.',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            _segmented(),
            const SizedBox(height: 4),
            _navigator(),
            const SizedBox(height: 4),
            _pair(
              _tint(
                'Sales',
                _money(st.revenue),
                Icons.shopping_cart,
                const Color(0xFFDDF1E3),
                green,
              ),
              isAdmin
                  ? _tint(
                      'Purchases',
                      _money(st.purchases),
                      Icons.shopping_cart_checkout,
                      const Color(0xFFDDEBFB),
                      const Color(0xFF2F7DE1),
                    )
                  : _tint(
                      'Orders',
                      '${st.orders}',
                      Icons.receipt_long,
                      const Color(0xFFDDEBFB),
                      const Color(0xFF2F7DE1),
                    ),
            ),
            const SizedBox(height: 10),
            _pair(
              _tint(
                'Profit',
                _money(st.profit),
                Icons.trending_up,
                const Color(0xFFDDF1E3),
                green,
              ),
              _tint(
                'Items sold',
                '${st.items}',
                Icons.inventory_2,
                const Color(0xFFEDE3F8),
                const Color(0xFF7B3FC4),
              ),
            ),
            const SizedBox(height: 14),
            _downloadRow(makeExport),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Sales Chart',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        subtitle,
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 190,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: _BarChartPainter(values, labels, step, green),
                    ),
                  ),
                ],
              ),
            ),
            _title('Summary'),
            _whiteCard(
              Column(
                children: [
                  _kv('Orders', '${st.orders}'),
                  _kv('Cost of goods sold', _money(st.cogs)),
                  _kv('Discounts given', _money(st.discount)),
                  _kv('Profit margin', margin),
                ],
              ),
            ),
            if (_mode == 'Daily') ...[
              _title('Invoices (${periodSales.length})'),
              if (periodSales.isEmpty)
                _whiteCard(
                  const Text(
                    'No sales on this day',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              for (final s in periodSales)
                Builder(
                  builder: (context) {
                    final d = s.data();
                    final when = (d['createdAt'] as Timestamp?)?.toDate();
                    final n = _list(d['items']).length;
                    return _line(
                      (d['invoiceNumber'] ?? 'Sale').toString(),
                      '${_date(when)} • $n item(s)',
                      _money(d['total']),
                      'Profit ${_money(d['grossProfit'])}',
                    );
                  },
                ),
            ],
            _title('Best-selling products'),
            if (shown.isEmpty)
              _whiteCard(
                const Text(
                  'No sales in this period',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            for (var n = 0; n < shown.length; n++)
              _line(
                '${n + 1}. ${shown[n]['name']}',
                '${shown[n]['qty']} sold',
                _money(shown[n]['revenue']),
                'Profit ${_money(shown[n]['profit'])}',
              ),
            if (isAdmin) ...[
              _title('Inventory valuation'),
              _whiteCard(
                Column(
                  children: [
                    _kv('Units in stock', '$units'),
                    _kv('Value at cost', _money(cost)),
                    _kv('Value at selling price', _money(retail)),
                    _kv('Potential profit', _money(retail - cost)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _loading() => const Center(child: CircularProgressIndicator());

  Widget _error(Object? e) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text('Could not load the reports\n$e'),
      ),
    );
  }

  // Admin: every sale, purchase and product.
  Widget _adminBody() {
    return StreamBuilder<_QS>(
      stream: _db
          .collection('sales')
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (context, sSnap) {
        return StreamBuilder<_QS>(
          stream: _db
              .collection('purchases')
              .orderBy('createdAt', descending: true)
              .snapshots(),
          builder: (context, uSnap) {
            return StreamBuilder<_QS>(
              stream: _db.collection('products').snapshots(),
              builder: (context, pSnap) {
                if (sSnap.hasError || uSnap.hasError || pSnap.hasError) {
                  return _error(sSnap.error ?? uSnap.error ?? pSnap.error);
                }
                if (!sSnap.hasData || !uSnap.hasData || !pSnap.hasData) {
                  return _loading();
                }
                return _content(
                  sSnap.data!.docs,
                  uSnap.data!.docs,
                  pSnap.data!.docs,
                  true,
                );
              },
            );
          },
        );
      },
    );
  }

  // Staff: only the sales this user made (matched by e-mail).
  // No orderBy here, so no extra Firestore index is needed;
  // the list is sorted in the app instead.
  Widget _staffBody(String email) {
    return StreamBuilder<_QS>(
      stream: _db
          .collection('sales')
          .where('createdBy', isEqualTo: email)
          .snapshots(),
      builder: (context, sSnap) {
        if (sSnap.hasError) return _error(sSnap.error);
        if (!sSnap.hasData) return _loading();

        final docs = [...sSnap.data!.docs]
          ..sort(
            (a, b) =>
                _millis(b.data()['createdAt'])
                    .compareTo(_millis(a.data()['createdAt'])),
          );
        return _content(docs, const [], const [], false);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.bar_chart),
            SizedBox(width: 10),
            Text('Reports'),
          ],
        ),
      ),
      body: user == null
          ? _loading()
          : StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: _db.collection('users').doc(user.uid).snapshots(),
              builder: (context, rSnap) {
                if (rSnap.hasError) return _error(rSnap.error);
                if (!rSnap.hasData) return _loading();
                final isAdmin = rSnap.data!.data()?['role'] == 'admin';
                return isAdmin ? _adminBody() : _staffBody(user.email ?? '');
              },
            ),
    );
  }
}

// ------------------------------------------------------------ BAR CHART

class _BarChartPainter extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  final int labelStep;
  final Color color;
  _BarChartPainter(this.values, this.labels, this.labelStep, this.color);

  void _text(
    Canvas canvas,
    String t,
    Offset o, {
    double width = 0,
    TextAlign align = TextAlign.left,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: const TextStyle(fontSize: 10, color: Colors.grey),
      ),
      textDirection: TextDirection.ltr,
      textAlign: align,
    )..layout(minWidth: width, maxWidth: width == 0 ? double.infinity : width);
    tp.paint(canvas, o);
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 36.0, bottom = 22.0, top = 8.0, right = 8.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    final n = values.length;
    if (n == 0 || w <= 0 || h <= 0) return;

    double maxV = values.fold(0.0, (m, v) => v > m ? v : m);
    if (maxV <= 0) maxV = 1;

    final grid = Paint()
      ..color = const Color(0xFFE3E9E5)
      ..strokeWidth = 1;
    for (int i = 0; i <= 3; i++) {
      final y = top + h - h * i / 3;
      canvas.drawLine(Offset(left, y), Offset(size.width - right, y), grid);
      _text(
        canvas,
        _short(maxV * i / 3),
        Offset(0, y - 6),
        width: left - 6,
        align: TextAlign.right,
      );
    }

    final slot = w / n;
    final barW = slot * 0.62;
    final paint = Paint()..color = color;

    for (int i = 0; i < n; i++) {
      final cx = left + slot * (i + 0.5);
      final barH = h * values[i] / maxV;
      if (barH > 0) {
        final r = RRect.fromRectAndCorners(
          Rect.fromLTWH(cx - barW / 2, top + h - barH, barW, barH),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        );
        canvas.drawRRect(r, paint);
      }
      if (i % labelStep == 0) {
        final tp = TextPainter(
          text: TextSpan(
            text: labels[i],
            style: const TextStyle(fontSize: 10, color: Colors.grey),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(cx - tp.width / 2, size.height - bottom + 6));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BarChartPainter old) => true;
}
