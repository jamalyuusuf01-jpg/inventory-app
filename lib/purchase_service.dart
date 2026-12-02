import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class PurchaseLine {
  final String productId;
  final int qty;
  final double unitCost;
  PurchaseLine(this.productId, this.qty, this.unitCost);
}

class PurchaseService {
  final _db = FirebaseFirestore.instance;

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // purchaseId is created once per purchase screen. Sending the same
  // purchase twice (double tap, retry) is rejected.
  Future<String> makePurchase({
    required String purchaseId,
    required String supplierId,
    required List<PurchaseLine> lines,
  }) async {
    if (lines.isEmpty) throw Exception('Add at least one product');
    if (lines.map((l) => l.productId).toSet().length != lines.length) {
      throw Exception('The same product is in the list twice');
    }
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid ?? 'unknown';

    return _db.runTransaction<String>((tx) async {
      final purchaseRef = _db.collection('purchases').doc(purchaseId);
      final counterRef = _db.collection('counters').doc('purchase');
      final supplierRef = _db.collection('suppliers').doc(supplierId);
      final products = _db.collection('products');

      // 1. READ everything first
      final purchaseSnap = await tx.get(purchaseRef);
      if (purchaseSnap.exists) {
        throw Exception('This purchase was already processed');
      }
      final supplierSnap = await tx.get(supplierRef);
      if (!supplierSnap.exists) throw Exception('Supplier not found');
      final counterSnap = await tx.get(counterRef);

      final snaps = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final l in lines) {
        snaps[l.productId] = await tx.get(products.doc(l.productId));
      }

      // 2. CHECK and calculate
      final items = <Map<String, dynamic>>[];
      double total = 0;
      for (final l in lines) {
        final snap = snaps[l.productId]!;
        if (!snap.exists) throw Exception('A product no longer exists');
        if (l.qty <= 0) throw Exception('Quantity must be at least 1');
        if (l.unitCost < 0) throw Exception('Cost cannot be negative');
        final p = snap.data()!;
        total += l.qty * l.unitCost;
        items.add({
          'productId': l.productId,
          'name': p['name'],
          'sku': p['sku'],
          'qty': l.qty,
          'unitCost': l.unitCost,
          'lineTotal': l.qty * l.unitCost,
        });
      }

      final next = ((counterSnap.data()?['value'] ?? 0) as num).toInt() + 1;
      final number = 'PUR-${next.toString().padLeft(6, '0')}';

      // 3. WRITE everything (all together, or nothing)
      tx.set(counterRef, {'value': next});

      for (final l in lines) {
        final p = snaps[l.productId]!.data()!;
        final prev = (p['quantity'] as num).toInt();
        final oldCost = (p['purchasePrice'] as num).toDouble();
        final newStock = prev + l.qty;

        // weighted average cost
        final avg = ((prev * oldCost) + (l.qty * l.unitCost)) / newStock;
        final newCost = double.parse(avg.toStringAsFixed(4));

        tx.update(products.doc(l.productId), {
          'quantity': newStock,
          'purchasePrice': newCost,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.set(_db.collection('stock_movements').doc(), {
          'productId': l.productId,
          'productName': p['name'],
          'type': 'purchase',
          'change': l.qty,
          'previousStock': prev,
          'newStock': newStock,
          'reference': number,
          'referenceId': purchaseId,
          'userId': uid,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      tx.set(purchaseRef, {
        'purchaseNumber': number,
        'supplierId': supplierId,
        'supplierName': supplierSnap.data()!['name'],
        'items': items,
        'total': total,
        'createdBy': uid,
        'createdByEmail': user?.email ?? '',
        'dateKey': _dateKey(DateTime.now()),
        'createdAt': FieldValue.serverTimestamp(),
      });

      return number;
    });
  }
}
