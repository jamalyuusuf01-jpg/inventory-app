import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'firebase_options.dart';
import 'login_screen.dart';
import 'home_screen.dart';
import 'products_screen.dart';
import 'sales_screen.dart';
import 'reports_screen.dart';
import 'profile_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF108A3E);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Inventory',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: green, primary: green),
        scaffoldBackgroundColor: const Color(0xFFF2F6F3),
        appBarTheme: const AppBarTheme(
          backgroundColor: green,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: green,
          foregroundColor: Colors.white,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: green,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return snap.hasData ? const AppShell() : const LoginScreen();
        },
      ),
    );
  }
}

// ============================================================
// ROLE HELPER (tells a screen if the user is admin)
// ============================================================

class RoleBuilder extends StatelessWidget {
  final Widget Function(BuildContext context, bool isAdmin) builder;
  const RoleBuilder({super.key, required this.builder});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return builder(context, false);
        if (!snap.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return builder(context, snap.data?.data()?['role'] == 'admin');
      },
    );
  }
}

// ============================================================
// BOTTOM NAVIGATION (tabs depend on the role)
// ============================================================

class _Tab {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final Widget page;
  _Tab(this.label, this.icon, this.activeIcon, this.page);
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  Widget _item(int i, int current, _Tab t) {
    const green = Color(0xFF108A3E);
    final selected = current == i;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _index = i),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        padding: EdgeInsets.symmetric(
          horizontal: selected ? 16 : 12,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          color: selected ? green.withOpacity(0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? t.activeIcon : t.icon,
              size: 24,
              color: selected ? green : Colors.black45,
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              child: selected
                  ? Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        t.label,
                        style: const TextStyle(
                          color: green,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RoleBuilder(
      builder: (context, isAdmin) {
        final tabs = [
          _Tab(
            'Home',
            Icons.home_outlined,
            Icons.home_rounded,
            const HomeScreen(),
          ),
          _Tab(
            'Products',
            Icons.inventory_2_outlined,
            Icons.inventory_2,
            const ProductsScreen(),
          ),
          _Tab(
            'Sales',
            Icons.shopping_cart_outlined,
            Icons.shopping_cart,
            const SalesScreen(),
          ),
          if (isAdmin)
            _Tab(
              'Reports',
              Icons.bar_chart_outlined,
              Icons.bar_chart_rounded,
              const ReportsScreen(),
            ),
          _Tab(
            'Profile',
            Icons.person_outline,
            Icons.person,
            const ProfileScreen(),
          ),
        ];
        final current = _index.clamp(0, tabs.length - 1);

        return Scaffold(
          body: IndexedStack(
            index: current,
            children: [for (final t in tabs) t.page],
          ),
          bottomNavigationBar: SafeArea(
            child: Center(
              heightFactor: 1,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 560),
                margin: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 18,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (int i = 0; i < tabs.length; i++)
                      _item(i, current, tabs[i]),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
