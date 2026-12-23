import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/topology_models.dart';
import '../../../core/models/unit_system.dart';
import '../../../core/theme/daylight_theme.dart';
import '../../../core/theme/responsive_layout.dart';
import '../../map/state/digital_twin_state.dart';

class SimulationBar extends ConsumerWidget {
  const SimulationBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(digitalTwinProvider);
    if (state.isCleanView) return const SizedBox.shrink();
    final controller = ref.read(digitalTwinProvider.notifier);
    final layout = ResponsiveLayout.of(context);

    final children = <Widget>[
      const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.bolt,
            color: DaylightThemeTokens.statusClosed,
            size: 16,
          ),
          SizedBox(width: 5),
          Text(
            'SCENARIO',
            style: TextStyle(
              color: DaylightThemeTokens.textSecondary,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
      DropdownButton<SimulationScenario>(
        value: state.scenario,
        dropdownColor: DaylightThemeTokens.surfaceHud,
        underline: const SizedBox.shrink(),
        isDense: true,
        style: const TextStyle(
          color: DaylightThemeTokens.textPrimary,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
        items: SimulationScenario.values
            .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
            .toList(),
        onChanged: (s) {
          if (s != null) controller.setScenario(s);
        },
      ),
      FilterChip(
        selected: state.isLive,
        label: Text(state.isLive ? 'LIVE SCADA' : 'REPLAY'),
        onSelected: controller.setLiveMode,
        selectedColor: DaylightThemeTokens.statusOpen.withValues(alpha: 0.16),
        backgroundColor: DaylightThemeTokens.surfaceChip,
        checkmarkColor: DaylightThemeTokens.statusOpen,
        side: const BorderSide(color: DaylightThemeTokens.borderSubtle),
        visualDensity: VisualDensity.compact,
        labelStyle: TextStyle(
          color: state.isLive
              ? DaylightThemeTokens.statusOpen
              : DaylightThemeTokens.textPrimary,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      SizedBox(
        width: layout.isCompact ? 110 : 145,
        child: Slider(
          value: state.timelineFactor,
          onChanged: controller.setTimelineFactor,
          activeColor: DaylightThemeTokens.pipePrimary,
        ),
      ),
      SegmentedButton<DistanceUnit>(
        segments: DistanceUnit.values
            .map((u) => ButtonSegment(value: u, label: Text(u.symbol)))
            .toList(),
        selected: {state.distanceUnit},
        onSelectionChanged: (set) => controller.setDistanceUnit(set.first),
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
        ),
      ),
      ActionChip(
        avatar: Icon(
          state.performanceMode == RenderPerformanceMode.highVisual
              ? Icons.auto_awesome
              : Icons.architecture,
          size: 14,
          color: DaylightThemeTokens.pipePrimary,
        ),
        label: Text(
          state.performanceMode.label,
          style: const TextStyle(
            color: DaylightThemeTokens.textPrimary,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: DaylightThemeTokens.surfaceChip,
        side: const BorderSide(color: DaylightThemeTokens.borderSubtle),
        visualDensity: VisualDensity.compact,
        onPressed: controller.togglePerformanceMode,
      ),
    ];

    return Container(
      margin: EdgeInsets.all(layout.isCompact ? 8 : 12),
      padding: EdgeInsets.symmetric(
        horizontal: layout.isCompact ? 10 : 14,
        vertical: layout.isCompact ? 6 : 9,
      ),
      decoration: BoxDecoration(
        color: DaylightThemeTokens.surfaceHud,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: DaylightThemeTokens.borderSubtle),
        boxShadow: DaylightThemeTokens.hudShadow,
      ),
      child: layout.isCompact
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    children[i],
                    if (i != children.length - 1) const SizedBox(width: 10),
                  ],
                ],
              ),
            )
          : Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: children,
            ),
    );
  }
}
