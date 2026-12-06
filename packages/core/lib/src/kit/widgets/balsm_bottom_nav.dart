import 'package:material_ui/material_ui.dart';

import '../../localization/core_messages.dart';
import '../tokens.dart';

/// Bottom nav tab definition.
class BalsmNavTab {
  const BalsmNavTab({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
}

/// Bottom nav bar porting prototype `.tabbar`.
/// P001 5-slot order: [Home, Card, Meds, Sessions, Settings].
/// Active: icon weight emphasis + primary color + 3pt top indicator pill.
/// Frosted glass backdrop.
class BalsmBottomNav extends StatelessWidget {
  const BalsmBottomNav({
    required this.tabs,
    required this.currentIndex,
    required this.onTap,
    super.key,
  });

  /// Default P001 tabs, in the language of [context].
  static List<BalsmNavTab> defaultTabs(BuildContext context) {
    final m = coreMessagesOf(context);
    return [
      BalsmNavTab(
        icon: Icons.home_outlined,
        activeIcon: Icons.home_rounded,
        label: m.nav_home,
      ),
      BalsmNavTab(
        icon: Icons.credit_card_outlined,
        activeIcon: Icons.credit_card_rounded,
        label: m.nav_card,
      ),
      BalsmNavTab(
        icon: Icons.medication_outlined,
        activeIcon: Icons.medication_rounded,
        label: m.nav_meds,
      ),
      BalsmNavTab(
        icon: Icons.devices_outlined,
        activeIcon: Icons.devices_rounded,
        label: m.nav_sessions,
      ),
      BalsmNavTab(
        icon: Icons.settings_outlined,
        activeIcon: Icons.settings_rounded,
        label: m.nav_settings,
      ),
    ];
  }

  final List<BalsmNavTab> tabs;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.paddingOf(context).bottom;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.white94, // 92% white
        border: Border(top: ContrastPalette.of(context).side),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.only(bottom: bottomPadding > 0 ? bottomPadding : 10),
        child: Row(
          children: tabs.asMap().entries.map((e) {
            final i = e.key;
            final tab = e.value;
            final isActive = i == currentIndex;
            return Expanded(
              child: _NavTab(
                tab: tab,
                isActive: isActive,
                onTap: () => onTap(i),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.tab,
    required this.isActive,
    required this.onTap,
  });

  final BalsmNavTab tab;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    // One node per tab: its name, the button role, and whether it is the
    // current one — the colour and indicator pill alone say nothing to a
    // screen reader.
    return Semantics(
      container: true,
      button: true,
      selected: isActive,
      inMutuallyExclusiveGroup: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // 60 is a floor, not a fixed height: Arabic glyphs and large system
        // text run taller, and a fixed box overflowed by 8px in Arabic.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 3pt top indicator pill
              AnimatedContainer(
                duration: Motion.base,
                curve: Motion.easeOut,
                height: 3,
                width: isActive ? 20 : 0,
                decoration: BoxDecoration(
                  color: palette.ink(AppColors.hueBlue),
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
              ),
              const SizedBox(height: 8),
              Icon(
                isActive ? tab.activeIcon : tab.icon,
                size: 22,
                color: palette.ink(isActive ? AppColors.hueBlue : palette.textHint),
              ),
              const SizedBox(height: 3),
              Text(
                tab.label,
                style: TextStyle(
                  fontSize: FontSizes.eyebrow,
                  fontWeight: FontWeight.w600,
                  // hueBlue600: 11px hueBlue on the bar is 3.7:1, under 4.5.
                  color: palette.ink(isActive ? AppColors.hueBlue600 : palette.textHint),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
