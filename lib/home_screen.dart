import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'auth_service.dart';
import 'categories_screen.dart';
import 'common_widgets.dart';
import 'products_screen.dart';
import 'stock_screen.dart';
import 'sales_screen.dart';
import 'suppliers_screen.dart';
import 'purchases_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'seed_data.dart';

typedef _QS = QuerySnapshot<Map<String, dynamic>>;
typedef _Doc = QueryDocumentSnapshot<Map<String, dynamic>>;

const _green = Color(0xFF0F8A3C);
const _greenLight = Color(0xFF18A049);

String _two(int n) => n.toString().padLeft(2, '0');
String _key(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
String _date(DateTime? d) =>
    d == null ? '' : '${_key(d)} ${_two(d.hour)}:${_two(d.minute)}';

double _n(dynamic v) => v is num ? v.toDouble() : 0.0;

String _fmt(double v) {
  final parts = v.toStringAsFixed(2).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (m) => ',',
  );
  return '$whole.${parts[1]}';
}

String _short(double v) {
  if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
  if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}k';
  return v < 10 ? v.toStringAsFixed(1) : v.toStringAsFixed(0);
}

double? _growth(double cur, double prev) =>
    prev > 0 ? (cur - prev) / prev * 100 : null;

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

void _open(BuildContext context, Widget screen) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
}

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

// ------------------------------------------------------------ MAIN SHELL

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    // If another screen already wraps this one (it has its own Scaffold and
    // navigation bar), show only the dashboard so there is a single bar.
    final wrapped = Scaffold.maybeOf(context) != null;
    if (wrapped) return const _HomeTab();

    final pages = <Widget>[
      const _HomeTab(),
      const ProductsScreen(),
      const SalesScreen(),
      const ReportsScreen(),
      const _MoreTab(),
    ];

    return Scaffold(
      body: pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFD7EEDD),
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Products',
          ),
          NavigationDestination(
            icon: Icon(Icons.shopping_cart_outlined),
            selectedIcon: Icon(Icons.shopping_cart),
            label: 'Sales',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Reports',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'More',
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- HOME TAB

class _HomeTab extends StatelessWidget {
  const _HomeTab();

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser!;

    return Scaffold(
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .snapshots(),
        builder: (context, snap) {
          // Wait for the role, so a staff user never asks for admin data.
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snap.data?.data();
          final name = (data?['name'] ?? '').toString().trim();
          final first = name.isEmpty ? '' : name.split(' ').first;
          final isAdmin = data?['role'] == 'admin';

          return SingleChildScrollView(
            child: _Dashboard(first: first, isAdmin: isAdmin),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------- DASHBOARD

class _Dashboard extends StatefulWidget {
  final String first;
  final bool isAdmin;
  const _Dashboard({required this.first, required this.isAdmin});

  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  final _db = FirebaseFirestore.instance;
  String _range = 'Last 7 days';

  // ---- page frame: green header + content

  Widget _page(Widget? stats, List<Widget> children) {
    final top = MediaQuery.of(context).padding.top;
    final h = DateTime.now().hour;
    final greeting = h < 12
        ? 'Good morning!'
        : (h < 17 ? 'Good afternoon!' : 'Good evening!');
    final first = widget.first;
    final role = widget.isAdmin ? 'Admin' : 'Staff';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(16, top + 16, 16, 18),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_green, _greenLight],
            ),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              first.isEmpty ? 'Hello! 👋' : 'Hello, $first 👋',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$greeting  •  $role',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 15,
                              ),
                            ),
                          ],
                        ),
                      ),
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: Colors.white,
                        child: Text(
                          first.isNotEmpty ? first[0].toUpperCase() : '?',
                          style: const TextStyle(
                            color: _green,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (stats != null) ...[const SizedBox(height: 18), stats],
                ],
              ),
            ),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ---- small pieces

  Widget _stat(String label, String value, IconData icon, {double? growth}) {
    return Container(
      constraints: const BoxConstraints(minHeight: 84),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF38BC5E), Color(0xFF1E9A47)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.22),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (growth != null)
                  Row(
                    children: [
                      Icon(
                        growth >= 0 ? Icons.arrow_upward : Icons.arrow_downward,
                        size: 12,
                        color: Colors.white,
                      ),
                      Text(
                        ' ${growth.abs().toStringAsFixed(0)}%',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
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

  Widget _action(IconData icon, String label, Widget screen) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _open(context, screen),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFFDDF1E3),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: _green),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickActions() {
    final items = widget.isAdmin
        ? <Widget>[
            _action(Icons.inventory_2, 'Products', const ProductsScreen()),
            _action(Icons.add_box, 'Add Product', const ProductForm()),
            _action(
              Icons.add_shopping_cart,
              'Purchase',
              const NewPurchaseScreen(),
            ),
            _action(Icons.warehouse, 'Stock', const StockScreen()),
            _action(Icons.local_shipping, 'Suppliers', const SuppliersScreen()),
            _action(Icons.receipt_long, 'Purchases', const PurchasesScreen()),
            _action(Icons.category, 'Categories', const CategoriesScreen()),
            _action(Icons.bar_chart, 'Reports', const ReportsScreen()),
            _action(Icons.manage_accounts, 'Users', const UsersScreen()),
          ]
        : <Widget>[
            _action(Icons.inventory_2, 'Products', const ProductsScreen()),
            _action(Icons.point_of_sale, 'New Sale', const SalesScreen()),
            _action(Icons.warehouse, 'Stock', const StockScreen()),
          ];

    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.95,
      children: items,
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
      child: Text(
        text,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _mini(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _alertBanner(int n) {
    if (n == 0) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFDDF1E3),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Row(
          children: [
            Icon(Icons.check_circle_outline, color: Colors.green),
            SizedBox(width: 10),
            Text(
              'All products are well stocked',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFFDE7E7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.warning_amber_rounded, color: Colors.red),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Low Stock Alert',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                Text('$n Products', style: const TextStyle(color: Colors.grey)),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _open(context, const StockScreen()),
            child: const Text('View All'),
          ),
        ],
      ),
    );
  }

  // ---- the product list on the dashboard

  Widget _productsCard(List<_Doc> products) {
    final sorted = [...products]
      ..sort(
        (a, b) => (a.data()['name'] ?? '').toString().toLowerCase().compareTo(
          (b.data()['name'] ?? '').toString().toLowerCase(),
        ),
      );
    final shown = sorted.take(5).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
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
                  'Products',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: () => _open(context, const ProductsScreen()),
                child: Text('View All (${products.length})'),
              ),
            ],
          ),
          if (shown.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No products yet',
                style: TextStyle(color: Colors.grey),
              ),
            ),
          for (final d in shown)
            Builder(
              builder: (context) {
                final p = d.data();
                final qty = _n(p['quantity']).toInt();
                final min = _n(p['minStock']).toInt();
                final (label, fg, bg) = _status(qty, min);
                return InkWell(
                  onTap: () => _open(context, const ProductsScreen()),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        ProductImage(
                          url: (p['imageUrl'] ?? '').toString(),
                          size: 46,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (p['name'] ?? '').toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${p['sku'] ?? ''} • Stock $qty',
                                style: const TextStyle(color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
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
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _recent(String title, List<Widget> rows, String empty) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          if (rows.isEmpty)
            Text(empty, style: const TextStyle(color: Colors.grey))
          else
            ...rows,
        ],
      ),
    );
  }

  Widget _row(String title, String subtitle, String amount) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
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
          Text(amount, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  // ---- STAFF view: only what staff can read (products)

  Widget _staffView(List<_Doc> products) {
    int units = 0, low = 0, out = 0;
    for (final d in products) {
      final p = d.data();
      final q = _n(p['quantity']).toInt();
      final m = _n(p['minStock']).toInt();
      units += q;
      if (q <= 0) {
        out++;
      } else if (q <= m) {
        low++;
      }
    }

    final stats = Column(
      children: [
        _pair(
          _stat('Total Products', '${products.length}', Icons.inventory_2),
          _stat('Units in Stock', '$units', Icons.warehouse),
        ),
        const SizedBox(height: 10),
        _pair(
          _stat('Low Stock', '$low', Icons.warning_amber_rounded),
          _stat('Out of Stock', '$out', Icons.remove_shopping_cart),
        ),
      ],
    );

    return _page(stats, [
      _sectionTitle('Quick Actions'),
      _quickActions(),
      const SizedBox(height: 18),
      _alertBanner(low + out),
      const SizedBox(height: 14),
      _productsCard(products),
    ]);
  }

  // ---- ADMIN view: everything

  Widget _adminView(
    List<_Doc> products,
    List<_Doc> sales,
    List<_Doc> purchases,
    bool partial,
  ) {
    double invValue = 0;
    int units = 0;
    int alerts = 0;
    for (final d in products) {
      final p = d.data();
      final q = _n(p['quantity']).toInt();
      final m = _n(p['minStock']).toInt();
      invValue += q * _n(p['purchasePrice']);
      units += q;
      if (q <= m) alerts++;
    }

    final now = DateTime.now();
    final today = _key(now);
    final thisPrefix = '${now.year}-${_two(now.month)}-';
    final lm = DateTime(now.year, now.month - 1);
    final lastPrefix = '${lm.year}-${_two(lm.month)}-';

    double totalSales = 0, totalProfit = 0, salesToday = 0;
    double salesThis = 0, salesLast = 0;
    double profitThis = 0, profitLast = 0;
    final byDay = <String, double>{};

    for (final s in sales) {
      final d = s.data();
      final total = _n(d['total']);
      final profit = _n(d['grossProfit']);
      var k = (d['dateKey'] ?? '').toString();
      if (k.isEmpty) {
        final ts = (d['createdAt'] as Timestamp?)?.toDate();
        if (ts != null) k = _key(ts);
      }
      totalSales += total;
      totalProfit += profit;
      byDay[k] = (byDay[k] ?? 0) + total;
      if (k == today) salesToday += total;
      if (k.startsWith(thisPrefix)) {
        salesThis += total;
        profitThis += profit;
      } else if (k.startsWith(lastPrefix)) {
        salesLast += total;
        profitLast += profit;
      }
    }

    double totalPurchases = 0;
    for (final u in purchases) {
      totalPurchases += _n(u.data()['total']);
    }

    final values = <double>[];
    final labels = <String>[];
    if (_range == 'Last 7 days') {
      for (int i = 6; i >= 0; i--) {
        final d = now.subtract(Duration(days: i));
        values.add(byDay[_key(d)] ?? 0);
        labels.add(_weekdays[d.weekday - 1]);
      }
    } else {
      for (int day = 1; day <= now.day; day++) {
        values.add(byDay['$thisPrefix${_two(day)}'] ?? 0);
        labels.add('$day');
      }
    }

    final stats = Column(
      children: [
        _pair(
          _stat('Total Products', '${products.length}', Icons.inventory_2),
          _stat(
            'Total Sales',
            _fmt(totalSales),
            Icons.bar_chart,
            growth: _growth(salesThis, salesLast),
          ),
        ),
        const SizedBox(height: 10),
        _pair(
          _stat('Total Purchases', _fmt(totalPurchases), Icons.shopping_cart),
          _stat(
            'Profit',
            _fmt(totalProfit),
            Icons.monetization_on,
            growth: _growth(profitThis, profitLast),
          ),
        ),
      ],
    );

    return _page(stats, [
      if (partial)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            'Some figures could not be loaded (check the Firestore rules).',
            style: TextStyle(color: Colors.orange.shade800),
          ),
        ),
      _sectionTitle('Quick Actions'),
      _quickActions(),
      const SizedBox(height: 18),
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
                    'Sales Overview',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFFD5DDD8)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _range,
                      isDense: true,
                      items: const [
                        DropdownMenuItem(
                          value: 'Last 7 days',
                          child: Text('Last 7 days'),
                        ),
                        DropdownMenuItem(
                          value: 'This month',
                          child: Text('This month'),
                        ),
                      ],
                      onChanged: (v) => setState(() => _range = v ?? _range),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 190,
              width: double.infinity,
              child: CustomPaint(
                painter: _LineChartPainter(values, labels, _green),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      _alertBanner(alerts),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(child: _mini('Sales today', _fmt(salesToday))),
          const SizedBox(width: 10),
          Expanded(child: _mini('Units in stock', '$units')),
          const SizedBox(width: 10),
          Expanded(child: _mini('Inventory value', _fmt(invValue))),
        ],
      ),
      const SizedBox(height: 14),
      _productsCard(products),
      const SizedBox(height: 14),
      _recent(
        'Recent sales',
        sales.take(5).map((s) {
          final d = s.data();
          final when = (d['createdAt'] as Timestamp?)?.toDate();
          return _row(
            (d['invoiceNumber'] ?? 'Sale').toString(),
            _date(when),
            _fmt(_n(d['total'])),
          );
        }).toList(),
        'No sales yet',
      ),
      const SizedBox(height: 10),
      _recent(
        'Recent purchases',
        purchases.take(5).map((u) {
          final d = u.data();
          final when = (d['createdAt'] as Timestamp?)?.toDate();
          final title = (d['purchaseNumber'] ?? d['productName'] ?? 'Purchase')
              .toString();
          final supplier = (d['supplierName'] ?? '').toString();
          return _row(
            supplier.isEmpty ? title : '$title • $supplier',
            _date(when),
            _fmt(_n(d['total'])),
          );
        }).toList(),
        'No purchases yet',
      ),
    ]);
  }

  // ---- build

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<_QS>(
      stream: _db.collection('products').snapshots(),
      builder: (context, pSnap) {
        if (pSnap.hasError) {
          return _page(null, [
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text('Could not load the products.\n${pSnap.error}'),
            ),
          ]);
        }
        if (!pSnap.hasData) {
          return _page(null, const [
            Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          ]);
        }

        final products = pSnap.data!.docs;

        // Staff never asks for sales or purchases.
        if (!widget.isAdmin) return _staffView(products);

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
                final waiting =
                    (!sSnap.hasData && !sSnap.hasError) ||
                    (!uSnap.hasData && !uSnap.hasError);
                if (waiting) {
                  return _page(null, const [
                    Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ]);
                }
                return _adminView(
                  products,
                  sSnap.data?.docs ?? const [],
                  uSnap.data?.docs ?? const [],
                  sSnap.hasError || uSnap.hasError,
                );
              },
            );
          },
        );
      },
    );
  }
}

// ----------------------------------------------------------- LINE CHART

class _LineChartPainter extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  final Color color;
  _LineChartPainter(this.values, this.labels, this.color);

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

    final pts = <Offset>[];
    for (int i = 0; i < n; i++) {
      final x = left + (n == 1 ? w / 2 : w * i / (n - 1));
      final y = top + h - h * values[i] / maxV;
      pts.add(Offset(x, y));
    }

    final line = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (int i = 1; i < n; i++) {
      final a = pts[i - 1];
      final b = pts[i];
      final mid = (b.dx - a.dx) / 2;
      line.cubicTo(a.dx + mid, a.dy, b.dx - mid, b.dy, b.dx, b.dy);
    }

    final fill = Path.from(line)
      ..lineTo(pts.last.dx, top + h)
      ..lineTo(pts.first.dx, top + h)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withOpacity(0.12));

    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );

    if (n <= 12) {
      final dot = Paint()..color = color;
      for (final p in pts) {
        canvas.drawCircle(p, 3.5, dot);
      }
    }

    final step = n <= 7 ? 1 : (n / 6).ceil();
    for (int i = 0; i < n; i += step) {
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: const TextStyle(fontSize: 10, color: Colors.grey),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(pts[i].dx - tp.width / 2, size.height - bottom + 6),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter old) => true;
}

// -------------------------------------------------------------- MORE TAB
// Only used when this screen shows its own navigation bar.

class _MoreTab extends StatelessWidget {
  const _MoreTab();

  Future<void> _reset(BuildContext context, String email) async {
    final m = ScaffoldMessenger.of(context);
    try {
      await AuthService().resetPassword(email);
      m.showSnackBar(SnackBar(content: Text('Reset email sent to $email')));
    } catch (_) {
      m.showSnackBar(
        const SnackBar(content: Text('Could not send the reset email')),
      );
    }
  }

  Future<void> _loadSample(BuildContext context) async {
    final m = ScaffoldMessenger.of(context);
    m.showSnackBar(const SnackBar(content: Text('Loading sample data...')));
    try {
      final result = await SeedData.run();
      m.hideCurrentSnackBar();
      m.showSnackBar(SnackBar(content: Text(result)));
    } catch (e) {
      m.hideCurrentSnackBar();
      m.showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  Widget _tile(
    BuildContext context,
    IconData icon,
    String label, {
    Widget? screen,
    VoidCallback? onTap,
  }) {
    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: const Color(0xFFDDF1E3),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: _green),
      ),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap ?? () => _open(context, screen!),
    );
  }

  Widget _group(List<Widget> children) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: children),
    );
  }

  Widget _heading(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser!;

    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .snapshots(),
        builder: (context, snap) {
          final data = snap.data?.data();
          if (data == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final name = (data['name'] ?? '').toString();
          final role = (data['role'] ?? 'staff').toString();
          final isAdmin = role == 'admin';

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 30,
                          backgroundColor: _green,
                          child: Text(
                            name.isNotEmpty ? name[0].toUpperCase() : '?',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                user.email ?? '',
                                style: const TextStyle(color: Colors.grey),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: _green.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  role,
                                  style: const TextStyle(
                                    color: _green,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  _heading('Manage'),
                  _group([
                    _tile(
                      context,
                      Icons.warehouse,
                      'Stock Management',
                      screen: const StockScreen(),
                    ),
                    if (isAdmin) ...[
                      _tile(
                        context,
                        Icons.local_shipping,
                        'Suppliers',
                        screen: const SuppliersScreen(),
                      ),
                      _tile(
                        context,
                        Icons.shopping_cart_checkout,
                        'Purchases',
                        screen: const PurchasesScreen(),
                      ),
                      _tile(
                        context,
                        Icons.category,
                        'Categories',
                        screen: const CategoriesScreen(),
                      ),
                      _tile(
                        context,
                        Icons.manage_accounts,
                        'Users',
                        screen: const UsersScreen(),
                      ),
                    ],
                  ]),
                  _heading('Account'),
                  _group([
                    _tile(
                      context,
                      Icons.lock_reset,
                      'Send password reset email',
                      onTap: () => _reset(context, user.email ?? ''),
                    ),
                    if (isAdmin)
                      _tile(
                        context,
                        Icons.cloud_download_outlined,
                        'Load sample data',
                        onTap: () => _loadSample(context),
                      ),
                  ]),
                  ElevatedButton.icon(
                    onPressed: () => AuthService().logout(),
                    icon: const Icon(Icons.logout),
                    label: const Text('Sign out'),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
