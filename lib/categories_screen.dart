import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class CategoriesScreen extends StatefulWidget {
  /// Set this from your login (true = admin).
  final bool isAdmin;

  const CategoriesScreen({Key? key, this.isAdmin = true}) : super(key: key);

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  final TextEditingController _newController = TextEditingController();

  final CollectionReference<Map<String, dynamic>> _categories =
      FirebaseFirestore.instance.collection('categories');

  // CHANGE these two names if your products use different ones.
  final CollectionReference<Map<String, dynamic>> _products = FirebaseFirestore
      .instance
      .collection('products');
  static const String _productCategoryIdField = 'categoryId';
  static const String _productCategoryNameField = 'category';

  bool _saving = false;

  @override
  void dispose() {
    _newController.dispose();
    super.dispose();
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// True if another category already has this name (ignores upper/lower case).
  Future<bool> _nameExists(String name, {String? exceptId}) async {
    final snap = await _categories.get();
    return snap.docs.any(
      (d) =>
          d.id != exceptId &&
          (d.data()['name'] ?? '').toString().toLowerCase() ==
              name.toLowerCase(),
    );
  }

  // ---------- Add ----------
  Future<void> _add() async {
    if (_saving) return;
    final name = _newController.text.trim();
    if (name.isEmpty) {
      _msg('Please enter a category name');
      return;
    }

    setState(() => _saving = true);
    try {
      if (await _nameExists(name)) {
        _msg('Category already exists');
        return;
      }
      await _categories.add({
        'name': name,
        'createdAt': FieldValue.serverTimestamp(),
      });
      _newController.clear();
      _msg('Category added');
    } catch (e) {
      _msg('Could not add: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------- Edit ----------
  Future<void> _edit(String id, String currentName) async {
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => _EditDialog(initialName: currentName),
    );

    if (!mounted) return;
    if (newName == null || newName.isEmpty || newName == currentName) return;

    try {
      if (await _nameExists(newName, exceptId: id)) {
        _msg('Category already exists');
        return;
      }

      await _categories.doc(id).update({
        'name': newName,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // Keep products in sync if they store the category NAME.
      await _renameInProducts(currentName, newName);

      _msg('Category updated');
    } catch (e) {
      _msg('Could not update: $e');
    }
  }

  Future<void> _renameInProducts(String oldName, String newName) async {
    final snap = await _products
        .where(_productCategoryNameField, isEqualTo: oldName)
        .get();
    if (snap.docs.isEmpty) return;

    // Firestore allows 500 writes per batch, so work in chunks.
    const chunk = 400;
    for (var i = 0; i < snap.docs.length; i += chunk) {
      final batch = FirebaseFirestore.instance.batch();
      final end = (i + chunk < snap.docs.length) ? i + chunk : snap.docs.length;
      for (final doc in snap.docs.sublist(i, end)) {
        batch.update(doc.reference, {_productCategoryNameField: newName});
      }
      await batch.commit();
    }
  }

  // ---------- Delete ----------

  /// True if at least one product uses this category.
  Future<bool> _isUsedByProducts(String id, String name) async {
    final byId = await _products
        .where(_productCategoryIdField, isEqualTo: id)
        .limit(1)
        .get();
    if (byId.docs.isNotEmpty) return true;

    final byName = await _products
        .where(_productCategoryNameField, isEqualTo: name)
        .limit(1)
        .get();
    return byName.docs.isNotEmpty;
  }

  Future<void> _delete(String id, String name) async {
    try {
      if (await _isUsedByProducts(id, name)) {
        _msg('Cannot delete "$name": products still use it');
        return;
      }
    } catch (e) {
      _msg('Could not check products: $e');
      return;
    }

    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete category'),
        content: Text('Delete "$name"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(80, 40)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    try {
      await _categories.doc(id).delete();
      _msg('Category deleted');
    } catch (e) {
      _msg('Could not delete: $e');
    }
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Categories'),
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          if (widget.isAdmin)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newController,
                      decoration: const InputDecoration(
                        hintText: 'New category',
                      ),
                      onSubmitted: (_) => _add(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(80, 48),
                    ),
                    onPressed: _saving ? null : _add,
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Add'),
                  ),
                ],
              ),
            ),
          Expanded(
            // Live list: updates by itself when data changes in Firestore.
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _categories.orderBy('name').snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text('Error: ${snapshot.error}'),
                    ),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final docs = snapshot.data?.docs ?? [];
                if (docs.isEmpty) {
                  return const Center(child: Text('No categories yet'));
                }

                return ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final name = (doc.data()['name'] ?? '').toString();

                    return ListTile(
                      title: Text(name),
                      trailing: widget.isAdmin
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit),
                                  onPressed: () => _edit(doc.id, name),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete),
                                  onPressed: () => _delete(doc.id, name),
                                ),
                              ],
                            )
                          : null,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Dialog owns its own controller, so it is disposed safely.
class _EditDialog extends StatefulWidget {
  final String initialName;

  const _EditDialog({required this.initialName});

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit category'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Category name'),
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(minimumSize: const Size(80, 40)),
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
