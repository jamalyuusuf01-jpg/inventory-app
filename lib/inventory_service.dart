import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class SaleLine {
  final String productId;
  final int qty;
  SaleLine(this.productId, this.qty);
}

class InventoryService {
  final _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _products =>
      _db.collection('products');
  CollectionReference<Map<String, dynamic>> get _movements =>
      _db.collection('stock_movements');

  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? 'unknown';

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ---------- PRODUCTS ----------

  Future<void> createProduct({
    required String name,
    required String sku,
    required String categoryId,
    required String categoryName,
    required double purchasePrice,
    required double sellingPrice,
    required int openingStock,
    required int minStock,
    String imageUrl = '',
  }) async {
    final dup = await _products.where('sku', isEqualTo: sku).limit(1).get();
    if (dup.docs.isNotEmpty) throw Exception('SKU "$sku" already exists');

    final ref = _products.doc();
    final batch = _db.batch();
    batch.set(ref, {
      'productId': ref.id,
      'name': name,
      'sku': sku,
      'categoryId': categoryId,
      'categoryName': categoryName,
      'purchasePrice': purchasePrice,
      'sellingPrice': sellingPrice,
      'quantity': openingStock,
      'minStock': minStock,
      'imageUrl': imageUrl,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (openingStock > 0) {
      batch.set(_movements.doc(), {
        'productId': ref.id,
        'productName': name,
        'type': 'opening',
        'change': openingStock,
        'previousStock': 0,
        'newStock': openingStock,
        'reference': 'Opening stock',
        'userId': _uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  // Note: quantity is NOT editable here. Stock only changes through
  // sales, purchases and adjustments.
  Future<void> updateProduct({
    required String id,
    required String name,
    required String sku,
    required String categoryId,
    required String categoryName,
    required double purchasePrice,
    required double sellingPrice,
    required int minStock,
    String imageUrl = '',
  }) async {
    final dup = await _products.where('sku', isEqualTo: sku).get();
    if (dup.docs.any((d) => d.id != id)) {
      throw Exception('SKU "$sku" already exists');
    }
    await _products.doc(id).update({
      'name': name,
      'sku': sku,
      'categoryId': categoryId,
      'categoryName': categoryName,
      'purchasePrice': purchasePrice,
      'sellingPrice': sellingPrice,
      'minStock': minStock,
      'imageUrl': imageUrl,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteProduct(String id) => _products.doc(id).delete();

  // ---------- ADJUSTMENTS ----------

  Future<void> adjustStock({
    required String productId,
    required int change,
    required String reason,
  }) {
    return _db.runTransaction<void>((tx) async {
      final ref = _products.doc(productId);
      final snap = await tx.get(ref);
      if (!snap.exists) throw Exception('Product not found');

      final p = snap.data()!;
      final prev = (p['quantity'] as num).toInt();
      final next = prev + change;
      if (next < 0) throw Exception('Stock cannot go below zero');

      tx.update(ref, {
        'quantity': next,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.set(_movements.doc(), {
        'productId': productId,
        'productName': p['name'],
        'type': 'adjustment',
        'change': change,
        'previousStock': prev,
        'newStock': next,
        'reference': reason,
        'userId': _uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // ---------- SALES ----------

  // saleId is created once per cart. If the same sale is sent twice
  // (double tap, retry), the second attempt is rejected.
  Future<String> makeSale({
    required String saleId,
    required List<SaleLine> lines,
    double discount = 0,
    String paymentMethod = 'Cash',
  }) async {
    if (lines.isEmpty) throw Exception('The cart is empty');
    if (lines.map((l) => l.productId).toSet().length != lines.length) {
      throw Exception('The same product is in the cart twice');
    }

    return _db.runTransaction<String>((tx) async {
      final saleRef = _db.collection('sales').doc(saleId);
      final counterRef = _db.collection('counters').doc('invoice');

      // 1. READ everything first
      final saleSnap = await tx.get(saleRef);
      if (saleSnap.exists) throw Exception('This sale was already processed');
      final counterSnap = await tx.get(counterRef);

      final snaps = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final l in lines) {
        snaps[l.productId] = await tx.get(_products.doc(l.productId));
      }

      // 2. CHECK stock and calculate
      final items = <Map<String, dynamic>>[];
      double subtotal = 0;
      double cogs = 0;

      for (final l in lines) {
        final snap = snaps[l.productId]!;
        if (!snap.exists) {
          throw Exception('A product in the cart no longer exists');
        }
        final p = snap.data()!;
        final stock = (p['quantity'] as num).toInt();
        if (l.qty <= 0) throw Exception('Quantity must be at least 1');
        if (l.qty > stock) {
          throw Exception(
            'Not enough stock for ${p['name']} (available: $stock)',
          );
        }

        final price = (p['sellingPrice'] as num).toDouble();
        final cost = (p['purchasePrice'] as num).toDouble();
        subtotal += price * l.qty;
        cogs += cost * l.qty;

        // purchase cost is saved INSIDE the sale item, so old profit
        // reports never change when the product price changes later
        items.add({
          'productId': l.productId,
          'name': p['name'],
          'sku': p['sku'],
          'imageUrl': p['imageUrl'] ?? '',
          'qty': l.qty,
          'unitPrice': price,
          'unitCost': cost,
          'lineTotal': price * l.qty,
          'lineCost': cost * l.qty,
        });
      }

      if (discount < 0 || discount > subtotal) {
        throw Exception('Discount is not valid');
      }
      final total = subtotal - discount;

      final next = ((counterSnap.data()?['value'] ?? 0) as num).toInt() + 1;
      final invoice = 'INV-${next.toString().padLeft(6, '0')}';

      // 3. WRITE everything (all together, or nothing)
      tx.set(counterRef, {'value': next});

      for (final l in lines) {
        final p = snaps[l.productId]!.data()!;
        final prev = (p['quantity'] as num).toInt();
        final newStock = prev - l.qty;
        tx.update(_products.doc(l.productId), {
          'quantity': newStock,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.set(_movements.doc(), {
          'productId': l.productId,
          'productName': p['name'],
          'type': 'sale',
          'change': -l.qty,
          'previousStock': prev,
          'newStock': newStock,
          'reference': invoice,
          'referenceId': saleId,
          'userId': _uid,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      final now = DateTime.now();
      tx.set(saleRef, {
        'invoiceNumber': invoice,
        'items': items,
        'subtotal': subtotal,
        'discount': discount,
        'paymentMethod': paymentMethod,
        'total': total,
        'cogs': cogs,
        'grossProfit': total - cogs,
        'cashierId': _uid,
        'cashierEmail': FirebaseAuth.instance.currentUser?.email ?? '',
        'dateKey': _dateKey(now),
        'createdAt': FieldValue.serverTimestamp(),
      });

      return invoice;
    });
  }
}
