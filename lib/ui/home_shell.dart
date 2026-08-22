import 'package:flutter/material.dart';

import 'dashboard_page.dart';
import 'records_page.dart';
import 'sale_form_page.dart';

/// Bottom-navigation shell holding the dashboard and the records list.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_index == 0 ? 'Finance Tracker' : 'Records'),
      ),
      body: IndexedStack(
        index: _index,
        children: const [DashboardPage(), RecordsPage()],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SaleFormPage()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Add record'),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            selectedIcon: Icon(Icons.insights),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Records',
          ),
        ],
      ),
    );
  }
}
