import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_colors.dart';

class FloatingDock extends StatelessWidget {
  final int activeIndex;
  final ValueChanged<int> onTabSelected;

  const FloatingDock({
    super.key,
    required this.activeIndex,
    required this.onTabSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF141414), // Deep matte black dock
        borderRadius: BorderRadius.circular(34),
        boxShadow: AppColors.dockShadow,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _DockItem(
            icon: Icons.home_rounded,
            isActive: activeIndex == 0,
            onTap: () => onTabSelected(0),
          ),
          _DockItem(
            icon: Icons.security_rounded,
            isActive: activeIndex == 1,
            onTap: () => onTabSelected(1),
          ),
          _DockItem(
            icon: Icons.auto_awesome_rounded,
            isActive: activeIndex == 2,
            onTap: () => onTabSelected(2),
          ),
          _DockItem(
            icon: Icons.bar_chart_rounded,
            isActive: activeIndex == 3,
            onTap: () => onTabSelected(3),
          ),
          _DockItem(
            icon: Icons.history_rounded,
            isActive: activeIndex == 4,
            onTap: () => onTabSelected(4),
          ),
        ],
      ),
    );
  }
}

class _DockItem extends StatelessWidget {
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const _DockItem({
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: isActive ? Colors.white : Colors.transparent,
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 22,
          color: isActive ? const Color(0xFF141414) : const Color(0xFF757575),
        ),
      ),
    );
  }
}
