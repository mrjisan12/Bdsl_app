import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/app_settings.dart';
import '../../core/services/backend_status_service.dart';
import '../../shared/widgets/app_background.dart';
import '../conversation/conversation_screen.dart';
import '../dictionary/dictionary_screen.dart';
import '../settings/settings_screen.dart';
import 'home_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _tabs = [
    _NavTab(
      label: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    _NavTab(
      label: 'Conversation',
      icon: Icons.forum_outlined,
      activeIcon: Icons.forum_rounded,
    ),
    _NavTab(
      label: 'Dictionary',
      icon: Icons.menu_book_outlined,
      activeIcon: Icons.menu_book_rounded,
    ),
    _NavTab(
      label: 'Settings',
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      BackendStatusService.instance.checkHealth();
    });
  }

  @override
  Widget build(BuildContext context) {
    const pages = [
      HomeScreen(),
      ConversationScreen(),
      DictionaryScreen(),
      SettingsScreen(),
    ];
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          bottom: false,
          child: IndexedStack(index: _index, children: pages),
        ),
      ),
      bottomNavigationBar: _InteractiveBottomNav(
        tabs: _tabs,
        selectedIndex: _index,
        onSelected: (value) {
          if (value != _index) {
            if (AppSettings.instance.hapticsEnabled) {
              HapticFeedback.selectionClick();
            }
            setState(() => _index = value);
          }
        },
      ),
    );
  }
}

class _NavTab {
  const _NavTab({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

class _InteractiveBottomNav extends StatelessWidget {
  const _InteractiveBottomNav({
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<_NavTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final barBg = isDark ? const Color(0xFF13192B) : Colors.white;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: barBg,
        border: Border(
          top: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: isDark ? .28 : .45),
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? .32 : .06),
            blurRadius: 14,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Row(
              children: List.generate(tabs.length, (i) {
                final tab = tabs[i];
                return Expanded(
                  child: _InteractiveNavItem(
                    tab: tab,
                    selected: i == selectedIndex,
                    onTap: () => onSelected(i),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _InteractiveNavItem extends StatefulWidget {
  const _InteractiveNavItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final _NavTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_InteractiveNavItem> createState() => _InteractiveNavItemState();
}

class _InteractiveNavItemState extends State<_InteractiveNavItem> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeColors = isDark
        ? const [Color(0xFF4F46E5), Color(0xFF0891B2)]
        : const [Color(0xFF4F46E5), Color(0xFF06B6D4)];

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOutCubic,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              width: widget.selected ? 52 : 38,
              height: 30,
              decoration: BoxDecoration(
                gradient: widget.selected
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: activeColors,
                      )
                    : null,
                borderRadius: BorderRadius.circular(999),
              ),
              child: AnimatedScale(
                scale: widget.selected ? 1.06 : 1.0,
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOutBack,
                child: Icon(
                  widget.selected ? widget.tab.activeIcon : widget.tab.icon,
                  size: 20,
                  color: widget.selected
                      ? Colors.white
                      : scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              widget.tab.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: (Theme.of(context).textTheme.labelSmall ??
                      const TextStyle(fontSize: 11))
                  .copyWith(
                fontWeight:
                    widget.selected ? FontWeight.w800 : FontWeight.w600,
                color: widget.selected
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
