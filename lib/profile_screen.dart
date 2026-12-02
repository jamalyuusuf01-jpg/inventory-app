import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'common_widgets.dart';

// ============================================================
// PROFILE
// ============================================================

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: child,
    );
  }

  Widget _title(String t, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Row(
        children: [
          Text(
            t,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const Spacer(),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _info(IconData icon, String label, String value) {
    final empty = value.trim().isEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: Colors.black45),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: Colors.black54, fontSize: 12),
                ),
                const SizedBox(height: 2),
                Text(
                  empty ? 'Not set' : value,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: empty ? Colors.black38 : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _resetPassword(BuildContext context, String email) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      messenger.showSnackBar(
        SnackBar(content: Text('Reset link sent to $email')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(cleanError(e))));
    }
  }

  Future<void> _logout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You will need to sign in again.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (ok == true) await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    final user = FirebaseAuth.instance.currentUser;
    final email = user?.email ?? '';
    final green = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: db.collection('users').doc(user?.uid).snapshots(),
            builder: (context, userSnap) {
              final u = userSnap.data?.data() ?? {};
              final isAdmin = u['role'] == 'admin';
              final name = (u['name'] ?? '').toString().trim();
              final shown = name.isNotEmpty ? name : email;
              final initial = shown.isEmpty
                  ? '?'
                  : shown.substring(0, 1).toUpperCase();

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // HEADER
                  _card(
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 38,
                          backgroundColor: green,
                          child: Text(
                            initial,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          shown,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (name.isNotEmpty && email.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              email,
                              style: const TextStyle(color: Colors.black54),
                            ),
                          ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: green.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            isAdmin ? 'Admin' : 'Staff',
                            style: TextStyle(
                              color: green,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // BUSINESS
                  StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                    stream: db
                        .collection('settings')
                        .doc('business')
                        .snapshots(),
                    builder: (context, bizSnap) {
                      final b = bizSnap.data?.data() ?? {};
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _title(
                            'Business information',
                            trailing: isAdmin
                                ? TextButton.icon(
                                    onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            BusinessInfoScreen(initial: b),
                                      ),
                                    ),
                                    icon: const Icon(Icons.edit, size: 18),
                                    label: const Text('Edit'),
                                  )
                                : null,
                          ),
                          _card(
                            child: Column(
                              children: [
                                _info(
                                  Icons.storefront,
                                  'Shop name',
                                  (b['name'] ?? '').toString(),
                                ),
                                const Divider(height: 1),
                                _info(
                                  Icons.location_on_outlined,
                                  'Address',
                                  (b['address'] ?? '').toString(),
                                ),
                                const Divider(height: 1),
                                _info(
                                  Icons.phone_outlined,
                                  'Phone',
                                  (b['phone'] ?? '').toString(),
                                ),
                                const Divider(height: 1),
                                _info(
                                  Icons.notes,
                                  'Receipt footer',
                                  (b['footer'] ?? '').toString(),
                                ),
                              ],
                            ),
                          ),
                          if (!isAdmin)
                            const Padding(
                              padding: EdgeInsets.only(top: 6, left: 4),
                              child: Text(
                                'Only an admin can edit this.',
                                style: TextStyle(
                                  color: Colors.black45,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),

                  // ACCOUNT
                  _title('Account'),
                  _card(
                    child: Column(
                      children: [
                        _info(Icons.email_outlined, 'Email', email),
                        const Divider(height: 1),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.lock_reset,
                            color: Colors.black45,
                          ),
                          title: const Text(
                            'Reset password',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text('We email you a reset link'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: email.isEmpty
                              ? null
                              : () => _resetPassword(context, email),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),
                  OutlinedButton.icon(
                    onPressed: () => _logout(context),
                    icon: const Icon(Icons.logout),
                    label: const Text('Log out'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

// ============================================================
// EDIT BUSINESS INFORMATION (admin)
// ============================================================

class BusinessInfoScreen extends StatefulWidget {
  final Map<String, dynamic> initial;
  const BusinessInfoScreen({super.key, required this.initial});

  @override
  State<BusinessInfoScreen> createState() => _BusinessInfoScreenState();
}

class _BusinessInfoScreenState extends State<BusinessInfoScreen> {
  late final TextEditingController _name;
  late final TextEditingController _address;
  late final TextEditingController _phone;
  late final TextEditingController _footer;
  bool _saving = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    final b = widget.initial;
    _name = TextEditingController(text: (b['name'] ?? '').toString());
    _address = TextEditingController(text: (b['address'] ?? '').toString());
    _phone = TextEditingController(text: (b['phone'] ?? '').toString());
    _footer = TextEditingController(text: (b['footer'] ?? '').toString());
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _phone.dispose();
    _footer.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = '';
    });

    try {
      await FirebaseFirestore.instance
          .collection('settings')
          .doc('business')
          .set({
            'name': _name.text.trim(),
            'address': _address.text.trim(),
            'phone': _phone.text.trim(),
            'footer': _footer.text.trim(),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Business information saved')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save. Only an admin can change this.';
      });
    }
  }

  OutlineInputBorder _border(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: c, width: w),
  );

  Widget _field(
    String label,
    TextEditingController c, {
    String? hint,
    int lines = 1,
    TextInputType? type,
  }) {
    final green = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          TextField(
            controller: c,
            maxLines: lines,
            keyboardType: type,
            decoration: InputDecoration(
              hintText: hint,
              filled: true,
              fillColor: Colors.white,
              border: _border(const Color(0xFFD5DDD8)),
              enabledBorder: _border(const Color(0xFFD5DDD8)),
              focusedBorder: _border(green, 1.6),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Business information')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Text(
                  'These details appear on every receipt.',
                  style: TextStyle(color: Colors.black54),
                ),
              ),
              _field('Shop name', _name, hint: 'Example: Hodan Mini Market'),
              _field('Address', _address, hint: 'Street, city'),
              _field(
                'Phone',
                _phone,
                hint: 'Example: +252 ...',
                type: TextInputType.phone,
              ),
              _field(
                'Receipt footer',
                _footer,
                hint: 'Example: Thank you for shopping with us!',
                lines: 2,
              ),
              if (_error.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEEEE),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.red),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                  ),
                ),
              ElevatedButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(_saving ? 'Saving...' : 'Save'),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
