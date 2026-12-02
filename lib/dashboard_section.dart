import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'common_widgets.dart';

typedef QS = QuerySnapshot<Map<String, dynamic>>;

class DashboardSection extends StatelessWidget {
  const DashboardSection({super.key});

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Widget _mini(String label, String value) {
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

  Widget _stat(
    BuildContext context,
    String label,
    String value,
    IconData icon,
  ) {
    final green = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, color: green),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(String title, {String? badge}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          if (badge != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFE6ECE8),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                badge,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _alertTile(Map<String, dynamic> p) {
    final q = (p['quantity'] as num).toInt();
    final m = (p['minStock'] as num).toInt();
    final out = q <= 0;
    final color = out ? Colors.red : Colors.orange;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            out ? Icons.error_outline : Icons.warning_amber_rounded,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              out
                  ? '${p['name']} is out of stock'
                  : '${p['name']}: only $q left (min $m)',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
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

  Widget _listCard(List<Widget> rows, String empty) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: rows.isEmpty
          ? Text(empty, style: const TextStyle(color: Colors.grey))
          : Column(children: rows),
    );
  }

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    final green = Theme.of(context).colorScheme.primary;

    return StreamBuilder<QS>(
      stream: db.collection('products').snapshots(),
      builder: (context, pSnap) {
        return StreamBuilder<QS>(
          stream: db
              .collection('sales')
              .orderBy('createdAt', descending: true)
              .snapshots(),
          builder: (context, sSnap) {
            return StreamBuilder<QS>(
              stream: db
                  .collection('purchases')
                  .orderBy('createdAt', descending: true)
                  .snapshots(),
              builder: (context, uSnap) {
                if (pSnap.hasError || sSnap.hasError || uSnap.hasError) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Could not load the dashboard.'),
                  );
                }
                if (!pSnap.hasData || !sSnap.hasData || !uSnap.hasData) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                final products = pSnap.data!.docs;
                final sales = sSnap.data!.docs;
                final purchases = uSnap.data!.docs;

                // ----- inventory numbers (from products) -----
                double invValue = 0;
                int units = 0;
                final alerts = <Map<String, dynamic>>[];
                for (final d in products) {
                  final p = d.data();
                  final q = (p['quantity'] as num).toInt();
                  final m = (p['minStock'] as num).toInt();
                  final cost = (p['purchasePrice'] as num).toDouble();
                  invValue += q * cost;
                  units += q;
                  if (q <= 0 || q <= m) alerts.add(p);
                }
                alerts.sort(
                  (a, b) =>
                      (a['quantity'] as num).compareTo(b['quantity'] as num),
                );

                // ----- sales numbers -----
                final today = _dateKey(DateTime.now());
                double salesToday = 0, profitToday = 0;
                double revenue = 0, gross = 0;
                int ordersToday = 0;
                for (final s in sales) {
                  final d = s.data();
                  final total = (d['total'] as num).toDouble();
                  final profit = (d['grossProfit'] as num).toDouble();
                  revenue += total;
                  gross += profit;
                  if (d['dateKey'] == today) {
                    salesToday += total;
                    profitToday += profit;
                    ordersToday++;
                  }
                }

                // ----- purchase numbers -----
                double purchasesTotal = 0;
                for (final u in purchases) {
                  purchasesTotal += (u.data()['total'] as num).toDouble();
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: green,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Sales today',
                            style: TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            money(salesToday),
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
                              _mini('Orders today', '$ordersToday'),
                              _mini('Profit today', money(profitToday)),
                              _mini('Stock alerts', '${alerts.length}'),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 2.3,
                      children: [
                        _stat(
                          context,
                          'Total products',
                          '${products.length}',
                          Icons.inventory_2_outlined,
                        ),
                        _stat(
                          context,
                          'Units in stock',
                          '$units',
                          Icons.layers_outlined,
                        ),
                        _stat(
                          context,
                          'Inventory value',
                          money(invValue),
                          Icons.warehouse_outlined,
                        ),
                        _stat(
                          context,
                          'Total purchases',
                          money(purchasesTotal),
                          Icons.shopping_cart_outlined,
                        ),
                        _stat(
                          context,
                          'Total revenue',
                          money(revenue),
                          Icons.payments_outlined,
                        ),
                        _stat(
                          context,
                          'Gross profit',
                          money(gross),
                          Icons.trending_up,
                        ),
                      ],
                    ),
                    _header(
                      'Stock alerts',
                      badge: alerts.isEmpty ? null : '${alerts.length}',
                    ),
                    if (alerts.isEmpty)
                      _listCard(const [], 'All products are well stocked.')
                    else ...[
                      ...alerts.take(6).map(_alertTile),
                      if (alerts.length > 6)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Text(
                            'and ${alerts.length - 6} more (see Stock)',
                            style: const TextStyle(color: Colors.grey),
                          ),
                        ),
                    ],
                    _header('Recent sales'),
                    _listCard(
                      sales.take(5).map((s) {
                        final d = s.data();
                        final when = (d['createdAt'] as Timestamp?)?.toDate();
                        return _row(
                          d['invoiceNumber'].toString(),
                          fmtDate(when),
                          money(d['total']),
                        );
                      }).toList(),
                      'No sales yet',
                    ),
                    _header('Recent purchases'),
                    _listCard(
                      purchases.take(5).map((u) {
                        final d = u.data();
                        final when = (d['createdAt'] as Timestamp?)?.toDate();
                        return _row(
                          '${d['purchaseNumber']} • ${d['supplierName']}',
                          fmtDate(when),
                          money(d['total']),
                        );
                      }).toList(),
                      'No purchases yet',
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}
