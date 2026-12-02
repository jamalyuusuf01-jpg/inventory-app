import 'package:flutter/material.dart';

String money(num v) => v.toStringAsFixed(2);

String cleanError(Object e) => e.toString().replaceFirst('Exception: ', '');

String fmtDate(DateTime? d) {
  if (d == null) return 'just now';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

Color stockColor(int qty, int min) {
  if (qty <= 0) return Colors.red;
  if (qty <= min) return Colors.orange;
  if (qty <= (min * 1.5).ceil()) return Colors.amber.shade700;
  return Colors.green;
}

String stockLabel(int qty, int min) {
  if (qty <= 0) return 'Out of stock';
  if (qty <= min) return 'Low: $qty';
  if (qty <= (min * 1.5).ceil()) return 'Near min: $qty';
  return '$qty in stock';
}

class StockChip extends StatelessWidget {
  final int qty;
  final int min;
  const StockChip({super.key, required this.qty, required this.min});

  @override
  Widget build(BuildContext context) {
    final c = stockColor(qty, min);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        stockLabel(qty, min),
        style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 12),
      ),
    );
  }
}

class ProductImage extends StatelessWidget {
  final String url;
  final double size;
  const ProductImage({super.key, required this.url, this.size = 56});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: size,
      height: size,
      color: const Color(0xFFE8F3EC),
      child: const Icon(Icons.inventory_2_outlined, color: Color(0xFF1E7A46)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: url.isEmpty
          ? placeholder
          : Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}

class StatusCard extends StatelessWidget {
  final Color color;
  final Widget child;
  const StatusCard({super.key, required this.color, required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Container(
          color: Colors.white,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 5, color: color),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: child,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
