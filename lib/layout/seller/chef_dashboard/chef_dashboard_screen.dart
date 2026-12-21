// ─────────────────────────────────────────
// Screen: ChefDashboardScreen
// Description: Chef & Seller overview panel (Phase 1 Screen 8).
//              Features: Open / Busy / Paused store status switcher,
//              Audio alert toggle, and 3 tabs:
//              1. Orders (with live active count badge)
//              2. Menu / Products (listings management)
//              3. Offers & Promotion (End of day box, Share for free, QR)
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/seller/chef_order_management/chef_order_management_screen.dart';
import 'package:odlua/layout/dishes/listings/listings_screen.dart';
import 'package:iconsax/iconsax.dart';
import 'package:odlua/layout/follow/follow_list_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';

class ChefDashboardScreen extends StatefulWidget {
  const ChefDashboardScreen({super.key});

  @override
  State<ChefDashboardScreen> createState() => _ChefDashboardScreenState();
}

class _ChefDashboardScreenState extends State<ChefDashboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _audioAlerts = true;
  final User? _user = FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    if (_user == null) {
      return;
    }
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(_user!.uid)
          .get();
      if (doc.exists && mounted) {
        final data = doc.data()!;
        setState(() {
          _audioAlerts = data['audioAlerts'] != false;
        });
      }
    } catch (e) {
      DebugHelper.logError('Error loading dashboard settings: $e');
    }
  }

  Future<void> _toggleAudioAlerts() async {
    if (_user == null) return;
    final newValue = !_audioAlerts;
    setState(() => _audioAlerts = newValue);
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(_user!.uid)
          .update({'audioAlerts': newValue});
    } catch (e) {
      DebugHelper.logError('Error updating audio alerts: $e');
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: Text(
          'chef_dashboard'.tr(),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 20,
            letterSpacing: -0.3,
            color: Color(0xFF173B2F),
          ),
        ),
        centerTitle: false,
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'my_followers'.tr(),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) =>
                      const FollowListScreen(mode: FollowListMode.followers)),
            ),
            icon: const Icon(Iconsax.profile_2user,
                color: Color(0xFF173B2F), size: 20),
          ),
          // Audio Alert Toggle
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              onPressed: _toggleAudioAlerts,
              tooltip: _audioAlerts ? 'Audio alert on' : 'Audio alert off',
              icon: Icon(
                _audioAlerts ? Iconsax.volume_high : Iconsax.volume_cross,
                color: _audioAlerts ? const Color(0xFF173B2F) : Colors.grey,
                size: 20,
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            height: 44,
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(14),
            ),
            child: TabBar(
              controller: _tabController,
              indicator: BoxDecoration(
                color: const Color(0xFF173B2F),
                borderRadius: BorderRadius.circular(12),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              indicatorPadding: const EdgeInsets.all(3),
              labelColor: Colors.white,
              unselectedLabelColor: Colors.grey.shade600,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
              dividerColor: Colors.transparent,
              tabs: [
                // Tab 1: Orders (PDF Page 29)
                Tab(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: _user == null
                        ? null
                        : FirebaseFirestore.instance
                            .collection('orders')
                            .where('chefId', isEqualTo: _user!.uid)
                            .where('status', whereIn: ['pending', 'active'])
                            .snapshots(),
                    builder: (context, snapshot) {
                      final count = snapshot.data?.docs.length ?? 0;
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Iconsax.document_text, size: 15),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              count > 0 ? '${'orders'.tr()} ($count)' : 'orders'.tr(),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),

                // Tab 2: Menu / Products
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Iconsax.reserve, size: 15),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'menu'.tr(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          ChefOrderManagementScreen(showAppBar: false),
          ChefListingsScreen(showAppBar: false),
        ],
      ),
    );
  }
}
