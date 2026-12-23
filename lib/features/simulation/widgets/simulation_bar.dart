import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/topology_models.dart';
import '../../../core/models/unit_system.dart';
import '../../map/state/digital_twin_state.dart';

class SimulationBar extends ConsumerWidget {
  const SimulationBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(digitalTwinProvider);
    final controller = ref.read(digitalTwinProvider.notifier);

    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xE60A131E),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF1E3A5F)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bolt, color: Color(0xFFFBBF24), size: 16),
              SizedBox(width: 6),
              Text(
                'SCENARIO',
                style: TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          DropdownButton<SimulationScenario>(
            value: state.scenario,
            dropdownColor: const Color(0xFF0F1E2E),
            underline: const SizedBox.shrink(),
            style: const TextStyle(color: Colors.white, fontSize: 12),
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
            selectedColor: const Color(0xFF065F46),
            backgroundColor: const Color(0xFF1E293B),
            labelStyle: const TextStyle(color: Colors.white, fontSize: 11),
          ),
          SizedBox(
            width: 150,
            child: Slider(
              value: state.timelineFactor,
              onChanged: controller.setTimelineFactor,
              activeColor: const Color(0xFF22D3EE),
            ),
          ),
          SegmentedButton<DistanceUnit>(
            segments: DistanceUnit.values
                .map((u) => ButtonSegment(value: u, label: Text(u.symbol)))
                .toList(),
            selected: {state.distanceUnit},
            onSelectionChanged: (set) => controller.setDistanceUnit(set.first),
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              foregroundColor: WidgetStateProperty.all(Colors.white),
            ),
          ),
          ActionChip(
            avatar: Icon(
              state.performanceMode == RenderPerformanceMode.highVisual
                  ? Icons.auto_awesome
                  : Icons.architecture,
              size: 15,
              color: const Color(0xFF22D3EE),
            ),
            label: Text(
              state.performanceMode == RenderPerformanceMode.highVisual
                  ? 'High Visual'
                  : 'CAD Vector',
              style: const TextStyle(color: Colors.white, fontSize: 11),
            ),
            backgroundColor: const Color(0xFF13293D),
            onPressed: controller.togglePerformanceMode,
          ),
        ],
      ),
    );
  }
}
