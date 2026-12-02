import 'package:cloud_firestore/cloud_firestore.dart';

import 'inventory_service.dart';

class _P {
  final String name;
  final String sku;
  final String category;
  final double buy;
  final double sell;
  final int stock;
  final int min;
  final String keyword;
  const _P(
    this.name,
    this.sku,
    this.category,
    this.buy,
    this.sell,
    this.stock,
    this.min,
    this.keyword,
  );
}

class SeedData {
  static const _categories = [
    'Drinks',
    'Snacks',
    'Dairy',
    'Bakery',
    'Household',
    'Personal Care',
  ];

  // name, sku, category, buy, sell, stock, min stock, photo keyword
  static const _products = [
    _P(
      'Mineral Water 500ml',
      'DRK-001',
      'Drinks',
      0.30,
      0.50,
      200,
      40,
      'water',
    ),
    _P('Orange Juice 1L', 'DRK-002', 'Drinks', 1.50, 2.50, 60, 15, 'juice'),
    _P('Cola 330ml Can', 'DRK-003', 'Drinks', 0.60, 1.00, 120, 30, 'cola'),
    _P('Black Tea 100 Bags', 'DRK-004', 'Drinks', 2.00, 3.50, 40, 10, 'tea'),
    _P('Potato Chips 150g', 'SNK-001', 'Snacks', 0.90, 1.50, 80, 20, 'chips'),
    _P('Chocolate Bar', 'SNK-002', 'Snacks', 0.50, 1.00, 150, 30, 'chocolate'),
    _P(
      'Salted Peanuts 200g',
      'SNK-003',
      'Snacks',
      1.10,
      1.80,
      50,
      12,
      'peanuts',
    ),
    _P('Biscuits Pack', 'SNK-004', 'Snacks', 0.70, 1.20, 90, 20, 'biscuits'),
    _P('Fresh Milk 1L', 'DAI-001', 'Dairy', 1.00, 1.60, 70, 20, 'milk'),
    _P('Yogurt 500g', 'DAI-002', 'Dairy', 1.20, 2.00, 45, 12, 'yogurt'),
    _P('Butter 250g', 'DAI-003', 'Dairy', 2.20, 3.20, 30, 8, 'butter'),
    _P('Cheese Slices 200g', 'DAI-004', 'Dairy', 2.00, 3.00, 6, 8, 'cheese'),
    _P('White Bread Loaf', 'BAK-001', 'Bakery', 0.60, 1.00, 60, 15, 'bread'),
    _P('Croissant', 'BAK-002', 'Bakery', 0.40, 0.80, 0, 10, 'croissant'),
    _P(
      'Dish Soap 500ml',
      'HOU-001',
      'Household',
      1.30,
      2.20,
      35,
      10,
      'dishsoap',
    ),
    _P(
      'Laundry Detergent 1kg',
      'HOU-002',
      'Household',
      3.50,
      5.50,
      25,
      6,
      'detergent',
    ),
    _P(
      'Toilet Paper 4 Rolls',
      'HOU-003',
      'Household',
      1.80,
      3.00,
      50,
      12,
      'toiletpaper',
    ),
    _P(
      'Bath Soap Bar',
      'PER-001',
      'Personal Care',
      0.50,
      0.90,
      100,
      25,
      'soap',
    ),
    _P(
      'Toothpaste 100ml',
      'PER-002',
      'Personal Care',
      1.20,
      2.00,
      60,
      15,
      'toothpaste',
    ),
    _P(
      'Shampoo 400ml',
      'PER-003',
      'Personal Care',
      2.50,
      4.00,
      30,
      8,
      'shampoo',
    ),
  ];

  // A real photo for the keyword. "lock" keeps the same photo every time.
  static String _img(_P p) {
    final lock = p.sku.hashCode.abs() % 1000;
    return 'https://loremflickr.com/300/300/${p.keyword}?lock=$lock';
  }

  // Safe to run many times: nothing is duplicated.
  static Future<String> run() async {
    final db = FirebaseFirestore.instance;
    final catIds = <String, String>{};
    int newCats = 0;

    for (final name in _categories) {
      final found = await db
          .collection('categories')
          .where('name', isEqualTo: name)
          .limit(1)
          .get();
      if (found.docs.isNotEmpty) {
        catIds[name] = found.docs.first.id;
      } else {
        final ref = await db.collection('categories').add({
          'name': name,
          'createdAt': FieldValue.serverTimestamp(),
        });
        catIds[name] = ref.id;
        newCats++;
      }
    }

    final svc = InventoryService();
    int added = 0;
    int imagesUpdated = 0;
    int unchanged = 0;

    for (final p in _products) {
      final existing = await db
          .collection('products')
          .where('sku', isEqualTo: p.sku)
          .limit(1)
          .get();

      if (existing.docs.isNotEmpty) {
        final doc = existing.docs.first;
        final current = (doc.data()['imageUrl'] ?? '').toString();
        // Replace empty images and the old green placeholder tiles only.
        // A photo link you pasted yourself is never changed.
        if (current.isEmpty || current.contains('placehold.co')) {
          await doc.reference.update({'imageUrl': _img(p)});
          imagesUpdated++;
        } else {
          unchanged++;
        }
        continue;
      }

      try {
        await svc.createProduct(
          name: p.name,
          sku: p.sku,
          categoryId: catIds[p.category]!,
          categoryName: p.category,
          purchasePrice: p.buy,
          sellingPrice: p.sell,
          openingStock: p.stock,
          minStock: p.min,
          imageUrl: _img(p),
        );
        added++;
      } catch (_) {
        unchanged++;
      }
    }

    return '$newCats categories, $added products added, $imagesUpdated images updated ($unchanged unchanged)';
  }
}
