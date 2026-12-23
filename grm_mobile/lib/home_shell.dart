import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'account_screen.dart';
import 'auth_state.dart';
import 'dashboard_screen.dart';
import 'leaderboard_screen.dart';
import 'notifications.dart';
import 'repairs_screen.dart';
import 'team_screen.dart';
import 'theme.dart';
import 'to_verify_screen.dart';
import 'widgets.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _i = 0;

  Future<void> _logout() async {
    final ok = await confirmDialog(
      context,
      title: 'Sign out?',
      message: "You'll need to sign in again to continue.",
      confirmText: 'Sign out',
    );
    if (ok && mounted) context.read<AuthState>().logout();
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthState>().profile!;
    final admin = me.role == 'admin';
    final staff = me.role != 'technician';
    final tabs = <(String, IconData, IconData, Widget)>[
      (
        'Repairs',
        Icons.assignment_outlined,
        Icons.assignment,
        const RepairsScreen(),
      ),
      if (staff)
        (
          'To Verify',
          Icons.fact_check_outlined,
          Icons.fact_check,
          const ToVerifyScreen(),
        ),
      (
        'Dashboard',
        Icons.insights_outlined,
        Icons.insights,
        const DashboardScreen(),
      ),
      (
        'Leaderboard',
        Icons.emoji_events_outlined,
        Icons.emoji_events,
        const LeaderboardScreen(),
      ),
      if (admin)
        ('Team', Icons.groups_outlined, Icons.groups, const TeamScreen()),
      ('Account', Icons.person_outline, Icons.person, const AccountScreen()),
    ];
    if (_i >= tabs.length) _i = 0;

    return NotificationWatcher(
      uid: me.id,
      role: me.role,
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 64,
          titleSpacing: 16,
          title: Row(
            children: [
              const Logo(size: 36),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  tabs[_i].$1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            Container(
              margin: const EdgeInsets.only(right: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: kLine),
              ),
              child: IconButton(
                onPressed: _logout,
                icon: const Icon(Icons.logout, size: 20, color: kInk),
                tooltip: 'Sign out',
              ),
            ),
          ],
        ),
        body: tabs[_i].$4,
        bottomNavigationBar: _BottomBar(
          items: [for (final t in tabs) (t.$1, t.$2, t.$3)],
          index: _i,
          onTap: (v) => setState(() => _i = v),
        ),
      ),
    );
  }
}

// Bottom bar that always shows every label and shrinks the text to fit,
// so nothing is cut off on narrow screens.
class _BottomBar extends StatelessWidget {
  final List<(String, IconData, IconData)> items;
  final int index;
  final ValueChanged<int> onTap;
  const _BottomBar({required this.items, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 0,
      shadowColor: kNavy.withOpacity(0.25),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: InkWell(
                  onTap: () => onTap(i),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: i == index ? kGold : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(i == index ? items[i].$3 : items[i].$2,
                          size: 24, color: i == index ? kNavy : kMuted),
                    ),
                    const SizedBox(height: 2),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          items[i].$1,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: i == index ? FontWeight.w800 : FontWeight.w600,
                            color: i == index ? kNavy : kMuted,
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
