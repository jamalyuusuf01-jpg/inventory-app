import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'common_widgets.dart';

typedef _UserDoc = QueryDocumentSnapshot<Map<String, dynamic>>;

const Color _green = Color(0xFF0B8F43);
const Color _background = Color(0xFFF5F7F6);
const Color _border = Color(0xFFE5EBE7);

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _search = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _update(
    BuildContext context,
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> data,
  ) async {
    try {
      await ref.update(data);

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('User updated successfully.'),
          backgroundColor: _green,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not update: ${cleanError(e)}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _summaryCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: _border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 23),
            const SizedBox(height: 12),
            Text(
              value,
              style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 3),
            Text(
              title,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _userCard(BuildContext context, _UserDoc doc, String me) {
    final user = doc.data();

    final isMe = doc.id == me;
    final approved = user['approved'] != false;
    final role = (user['role'] ?? 'staff').toString().toLowerCase();

    final isAdmin = role == 'admin';

    final statusColor = !approved
        ? Colors.orange
        : isAdmin
        ? _green
        : Colors.blueGrey;

    final name = (user['name'] ?? 'Unnamed user').toString();
    final email = (user['email'] ?? '').toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: _border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            Container(
              height: 48,
              width: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Text(
                name.isNotEmpty ? name[0].toUpperCase() : '?',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: statusColor,
                ),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$name${isMe ? ' (You)' : ''}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    email,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 7,
                    runSpacing: 5,
                    children: [
                      _chip(
                        isAdmin ? 'Admin' : 'Staff',
                        isAdmin ? _green : Colors.blueGrey,
                      ),
                      _chip(
                        approved ? 'Approved' : 'Pending approval',
                        approved ? _green : Colors.orange,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (!isMe)
              PopupMenuButton<String>(
                tooltip: 'User actions',
                onSelected: (value) {
                  if (value == 'approve') {
                    _update(context, doc.reference, {'approved': true});
                  } else if (value == 'block') {
                    _update(context, doc.reference, {'approved': false});
                  } else if (value == 'make_admin') {
                    _update(context, doc.reference, {'role': 'admin'});
                  } else if (value == 'make_staff') {
                    _update(context, doc.reference, {'role': 'staff'});
                  }
                },
                itemBuilder: (context) => [
                  if (!approved)
                    const PopupMenuItem(
                      value: 'approve',
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_outline, size: 19),
                          SizedBox(width: 9),
                          Text('Approve user'),
                        ],
                      ),
                    ),
                  if (approved)
                    const PopupMenuItem(
                      value: 'block',
                      child: Row(
                        children: [
                          Icon(Icons.block, size: 19),
                          SizedBox(width: 9),
                          Text('Block access'),
                        ],
                      ),
                    ),
                  if (!isAdmin)
                    const PopupMenuItem(
                      value: 'make_admin',
                      child: Row(
                        children: [
                          Icon(Icons.admin_panel_settings, size: 19),
                          SizedBox(width: 9),
                          Text('Make admin'),
                        ],
                      ),
                    ),
                  if (isAdmin)
                    const PopupMenuItem(
                      value: 'make_staff',
                      child: Row(
                        children: [
                          Icon(Icons.person_outline, size: 19),
                          SizedBox(width: 9),
                          Text('Make staff'),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;
    final me = currentUser?.uid ?? '';

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: const Text(
          'User Management',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('users').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text('Could not load users: ${snapshot.error}'),
              ),
            );
          }

          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: _green),
            );
          }

          final allUsers = snapshot.data!.docs.toList();

          int rank(_UserDoc doc) => doc.data()['approved'] == false ? 0 : 1;

          allUsers.sort((a, b) {
            final result = rank(a).compareTo(rank(b));

            if (result != 0) return result;

            return (a.data()['name'] ?? '').toString().toLowerCase().compareTo(
              (b.data()['name'] ?? '').toString().toLowerCase(),
            );
          });

          final pending = allUsers.where((d) => rank(d) == 0).length;
          final admins = allUsers
              .where((d) => (d.data()['role'] ?? 'staff') == 'admin')
              .length;
          final staff = allUsers.length - admins;

          final filteredUsers = allUsers.where((doc) {
            final user = doc.data();

            final name = (user['name'] ?? '').toString().toLowerCase();
            final email = (user['email'] ?? '').toString().toLowerCase();

            return name.contains(_search) || email.contains(_search);
          }).toList();

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  const Text(
                    'Manage your team',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'View users, manage access and assign roles.',
                    style: TextStyle(color: Colors.grey, fontSize: 13),
                  ),

                  const SizedBox(height: 22),

                  // SUMMARY CARDS
                  Row(
                    children: [
                      _summaryCard(
                        title: 'Total users',
                        value: '${allUsers.length}',
                        icon: Icons.people_outline,
                        color: _green,
                      ),
                      const SizedBox(width: 10),
                      _summaryCard(
                        title: 'Admins',
                        value: '$admins',
                        icon: Icons.admin_panel_settings_outlined,
                        color: Colors.blue,
                      ),
                      const SizedBox(width: 10),
                      _summaryCard(
                        title: 'Staff',
                        value: '$staff',
                        icon: Icons.badge_outlined,
                        color: Colors.orange,
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // PENDING APPROVAL NOTICE
                  if (pending > 0)
                    Container(
                      margin: const EdgeInsets.only(bottom: 18),
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: Colors.orange.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.hourglass_top, color: Colors.orange),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '$pending user(s) waiting for approval.',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // SEARCH
                  TextField(
                    controller: _searchController,
                    onChanged: (value) {
                      setState(() {
                        _search = value.trim().toLowerCase();
                      });
                    },
                    decoration: InputDecoration(
                      hintText: 'Search by name or email...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _search.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _search = '');
                              },
                              icon: const Icon(Icons.close),
                            ),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: const BorderSide(color: _border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: const BorderSide(color: _border),
                      ),
                    ),
                  ),

                  const SizedBox(height: 22),

                  // USER LIST HEADER
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Registered users',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Text(
                        '${filteredUsers.length} users',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 13),

                  if (filteredUsers.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(35),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: _border),
                      ),
                      child: const Column(
                        children: [
                          Icon(
                            Icons.people_outline,
                            size: 45,
                            color: Colors.grey,
                          ),
                          SizedBox(height: 12),
                          Text(
                            'No users found',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          SizedBox(height: 5),
                          Text(
                            'Try another search.',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    )
                  else
                    ...filteredUsers.map((doc) => _userCard(context, doc, me)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
