import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/topology_models.dart';
import '../../../data/datasources/arun_topology_data.dart';
import '../spatial/spatial_index.dart';
import '../state/digital_twin_state.dart';
import 'interactive_map_canvas.dart';

class SheetNavigatorAndSearch extends ConsumerWidget {
  const SheetNavigatorAndSearch({
    super.key,
    required this.cameraController,
  });

  final MapCameraController cameraController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(digitalTwinProvider);
    final controller = ref.read(digitalTwinProvider.notifier);
    final matches = _searchMatches(state);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Top Command Bar
        Container(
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
                  Icon(Icons.hub, color: Color(0xFF22D3EE), size: 18),
                  SizedBox(width: 8),
                  Text(
                    'ARUN DIGITAL TWIN · F-8014 / F-8015',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
              SizedBox(
                width: 220,
                height: 34,
                child: TextField(
                  onChanged: controller.setSearchQuery,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                  decoration: InputDecoration(
                    hintText: 'Search tag (F-8014, MOV-8002, OF-65110)...',
                    hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
                    prefixIcon: const Icon(Icons.search, size: 16, color: Color(0xFF94A3B8)),
                    filled: true,
                    fillColor: const Color(0xFF0F1E2E),
                    contentPadding: EdgeInsets.zero,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFF1E3A5F)),
                    ),
                  ),
                ),
              ),
              // Sheet selector chips
              SizedBox(
                height: 32,
                child: ListView(
                  shrinkWrap: true,
                  scrollDirection: Axis.horizontal,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: const Text('ALL', style: TextStyle(fontSize: 11)),
                        selected: state.activeSheetId == null,
                        onSelected: (_) {
                          controller.setActiveSheet(null);
                          cameraController.flyTo(const Offset(950000, 260000), 0.00045);
                        },
                      ),
                    ),
                    for (final sheet in ArunTopologyData.sheets)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(sheet.sheetId, style: const TextStyle(fontSize: 11)),
                          selected: state.activeSheetId == sheet.sheetId,
                          onSelected: (_) {
                            controller.setActiveSheet(sheet.sheetId);
                            cameraController.flyTo(sheet.focusMm, sheet.recommendedZoom);
                          },
                        ),
                      ),
                  ],
                ),
              ),
              DropdownButton<RevisionCode>(
                value: state.selectedRevision,
                dropdownColor: const Color(0xFF0F1E2E),
                underline: const SizedBox.shrink(),
                style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 12),
                items: RevisionCode.values
                    .map((r) => DropdownMenuItem(value: r, child: Text(r.label)))
                    .toList(),
                onChanged: (r) {
                  if (r != null) controller.setRevision(r);
                },
              ),
            ],
          ),
        ),
        // Layer Manager + Search Results
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final layer in MapLayerType.values)
                FilterChip(
                  label: Text(layer.label, style: const TextStyle(fontSize: 10.5)),
                  selected: state.visibleLayers.contains(layer),
                  onSelected: (_) => controller.toggleLayer(layer),
                  selectedColor: const Color(0xFF164E63),
                  backgroundColor: const Color(0xCC0A131E),
                  labelStyle: const TextStyle(color: Colors.white),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ),
        if (matches.isNotEmpty)
          Container(
            width: 300,
            margin: const EdgeInsets.only(left: 12, top: 8),
            decoration: BoxDecoration(
              color: const Color(0xF00B1522),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF1E3A5F)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: matches.take(5).map((m) {
                return ListTile(
                  dense: true,
                  title: Text(
                    m.tag,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontFamily: 'monospace',
                    ),
                  ),
                  subtitle: Text(
                    m.subtitle,
                    style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5),
                  ),
                  onTap: () {
                    controller.selectHit(m.hit);
                    controller.setSearchQuery('');
                    cameraController.flyTo(m.targetMm, 0.0022);
                  },
                );
              }).toList(),
            ),
          ),
      ],
    );
  }

  List<_SearchMatch> _searchMatches(DigitalTwinState state) {
    final q = state.searchQuery.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final results = <_SearchMatch>[];

    for (final a in ArunTopologyData.assets) {
      if (a.tag.toLowerCase().contains(q) || a.name.toLowerCase().contains(q)) {
        results.add(_SearchMatch(
          tag: a.tag,
          subtitle: '${a.type.label} · ${a.sheetId}',
          targetMm: a.positionMm,
          hit: HitTestResult(
            kind: HitTargetKind.asset,
            id: a.id,
            tag: a.tag,
            distanceMm: 0,
          ),
        ));
      }
    }
    for (final m in state.movStates.values) {
      if (m.tag.toLowerCase().contains(q)) {
        results.add(_SearchMatch(
          tag: m.tag,
          subtitle: 'MOV · ${m.sheetId}',
          targetMm: m.positionMm,
          hit: HitTestResult(
            kind: HitTargetKind.mov,
            id: m.id,
            tag: m.tag,
            distanceMm: 0,
          ),
        ));
      }
    }
    for (final p in ArunTopologyData.pipelines) {
      if (p.lineTag.toLowerCase().contains(q)) {
        results.add(_SearchMatch(
          tag: p.lineTag,
          subtitle: 'Pipeline · ${p.sheetId}',
          targetMm: p.pointsMm.first,
          hit: HitTestResult(
            kind: HitTargetKind.pipeline,
            id: p.id,
            tag: p.lineTag,
            distanceMm: 0,
          ),
        ));
      }
    }
    return results;
  }
}

class _SearchMatch {
  const _SearchMatch({
    required this.tag,
    required this.subtitle,
    required this.targetMm,
    required this.hit,
  });

  final String tag;
  final String subtitle;
  final Offset targetMm;
  final HitTestResult hit;
}
