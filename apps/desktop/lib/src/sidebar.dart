import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

import 'shell_state.dart';

class _NavItemSpec {
  const _NavItemSpec(this.destination, this.icon);
  final NavDestination destination;
  final TechnicalIconName icon;
}

const _primaryItems = <_NavItemSpec>[
  _NavItemSpec(NavDestination.home, TechnicalIconName.home),
  _NavItemSpec(NavDestination.discover, TechnicalIconName.discover),
  _NavItemSpec(NavDestination.search, TechnicalIconName.search),
];

const _libraryItems = <_NavItemSpec>[
  _NavItemSpec(NavDestination.library, TechnicalIconName.library),
  _NavItemSpec(NavDestination.likedSongs, TechnicalIconName.heart),
  _NavItemSpec(NavDestination.playlists, TechnicalIconName.playlist),
  _NavItemSpec(NavDestination.downloads, TechnicalIconName.download),
  _NavItemSpec(NavDestination.history, TechnicalIconName.history),
];

const _studioItems = <_NavItemSpec>[
  _NavItemSpec(NavDestination.audioStudio, TechnicalIconName.eq),
  _NavItemSpec(NavDestination.themeStudio, TechnicalIconName.palette),
  _NavItemSpec(NavDestination.settings, TechnicalIconName.settings),
];

/// Floating Liquid Glass navigation sidebar with collapse toggle.
class SoundBloomSidebar extends StatelessWidget {
  const SoundBloomSidebar({
    super.key,
    required this.controller,
  });

  final SoundBloomShellController controller;

  @override
  Widget build(BuildContext context) {
    final collapsed = controller.sidebarCollapsed;
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;
    final width = collapsed ? 76.0 : 216.0;

    return AnimatedContainer(
      duration: tokens.reducedMotion
          ? SoundBloomMotion.reducedMotion
          : SoundBloomMotion.pageTransition,
      curve: SoundBloomMotion.smoothOut,
      width: width,
      child: LiquidGlassSurface(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SidebarHeader(
              collapsed: collapsed,
              onToggleCollapse: controller.toggleSidebar,
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView(
                children: [
                  _NavSection(
                    title: 'BROWSE',
                    collapsed: collapsed,
                    items: _primaryItems,
                    selected: controller.destination,
                    onSelect: controller.selectDestination,
                  ),
                  const SizedBox(height: 14),
                  _NavSection(
                    title: 'COLLECTION',
                    collapsed: collapsed,
                    items: _libraryItems,
                    selected: controller.destination,
                    onSelect: controller.selectDestination,
                  ),
                  const SizedBox(height: 14),
                  _NavSection(
                    title: 'STUDIOS',
                    collapsed: collapsed,
                    items: _studioItems,
                    selected: controller.destination,
                    onSelect: controller.selectDestination,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarHeader extends StatelessWidget {
  const _SidebarHeader({
    required this.collapsed,
    required this.onToggleCollapse,
  });

  final bool collapsed;
  final VoidCallback onToggleCollapse;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (collapsed) {
      return Center(
        child: GestureDetector(
          onTap: onToggleCollapse,
          child: const SoundBloomBrandMark(size: 28),
        ),
      );
    }

    return Row(
      children: [
        const SoundBloomBrandMark(size: 28),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'SoundBloom',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
              Text(
                'Purest form',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Collapse sidebar',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
          onPressed: onToggleCollapse,
          icon: const TechnicalIcon(TechnicalIconName.more, size: 18),
        ),
      ],
    );
  }
}

class _NavSection extends StatelessWidget {
  const _NavSection({
    required this.title,
    required this.collapsed,
    required this.items,
    required this.selected,
    required this.onSelect,
  });

  final String title;
  final bool collapsed;
  final List<_NavItemSpec> items;
  final NavDestination selected;
  final ValueChanged<NavDestination> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;

    return Column(
      crossAxisAlignment:
          collapsed ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        if (!collapsed)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text(
              title,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        for (final item in items)
          _NavTile(
            item: item,
            collapsed: collapsed,
            isSelected: item.destination == selected,
            accentColor: tokens.iceBlueAccent,
            onTap: () => onSelect(item.destination),
          ),
      ],
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.item,
    required this.collapsed,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
  });

  final _NavItemSpec item;
  final bool collapsed;
  final bool isSelected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fgColor = isSelected
        ? Colors.white
        : theme.colorScheme.onSurface.withValues(alpha: 0.78);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Tooltip(
        message: collapsed ? item.destination.label : '',
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: AnimatedContainer(
            duration: SoundBloomMotion.hover,
            padding: EdgeInsets.symmetric(
              horizontal: collapsed ? 12 : 12,
              vertical: 9,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: isSelected
                  ? LinearGradient(
                      colors: [
                        accentColor.withValues(alpha: 0.85),
                        const Color(0xFF6366F1).withValues(alpha: 0.82),
                      ],
                    )
                  : null,
            ),
            child: Row(
              mainAxisAlignment: collapsed
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                TechnicalIcon(
                  item.icon,
                  size: 18,
                  color: fgColor,
                  semanticLabel: item.destination.label,
                ),
                if (!collapsed) ...[
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      item.destination.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: fgColor,
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
