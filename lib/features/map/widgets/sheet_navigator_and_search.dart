import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/topology_models.dart';
import '../../../core/theme/daylight_theme.dart';
import '../../../data/datasources/arun_topology_data.dart';
import '../../../data/datasources/inspection_report_data.dart';
import '../controllers/map_camera_controller.dart';
import '../spatial/spatial_index.dart';
import '../state/digital_twin_state.dart';

class SheetNavigatorAndSearch extends ConsumerWidget {
  const SheetNavigatorAndSearch({
    super.key,
    required this.cameraController,
  });

  final MapCameraController cameraController;

  static const String _companiesBanner =
      'PT. PEMA GLOBAL ENERGI  ·  PT. PERTA ARUN GAS  ·  PT. NUSANTARA SERTIFIKASI INDONESIA';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(digitalTwinProvider);
    final controller = ref.read(digitalTwinProvider.notifier);

    // Minimal header when Clean View is active (pipes + tanks + codes only)
    if (state.isCleanView) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: DaylightThemeTokens.surfaceHud,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: DaylightThemeTokens.borderSubtle),
                  boxShadow: DaylightThemeTokens.hudShadow,
                ),
                child: const Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(
                      Icons.hub_outlined,
                      color: DaylightThemeTokens.pipePrimary,
                      size: 18,
                    ),
                    Text(
                      'F-8014 & F-8015 PIPING LAYOUT (CLEAN VIEW)',
                      style: TextStyle(
                        color: DaylightThemeTokens.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                    Text(
                      _companiesBanner,
                      style: TextStyle(
                        color: DaylightThemeTokens.textSecondary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: DaylightThemeTokens.pipePrimary,
                foregroundColor: Colors.white,
                elevation: 2,
              ),
              onPressed: controller.toggleCleanView,
              icon: const Icon(Icons.layers, size: 16),
              label: const Text('Show Full HUD', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
      );
    }

    final matches = _searchMatches(state);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Top Command Bar
        Container(
          margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: DaylightThemeTokens.surfaceHud,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: DaylightThemeTokens.borderSubtle),
            boxShadow: DaylightThemeTokens.hudShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1: Branding + Stakeholders + Clean View & Report Actions
              Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.hub_outlined,
                        color: DaylightThemeTokens.pipePrimary,
                        size: 18,
                      ),
                      SizedBox(width: 7),
                      Text(
                        'ARUN DIGITAL TWIN · F-8014 / F-8015',
                        style: TextStyle(
                          color: DaylightThemeTokens.textPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                  const Text(
                    _companiesBanner,
                    style: TextStyle(
                      color: DaylightThemeTokens.textSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  ActionChip(
                    avatar: const Icon(
                      Icons.cleaning_services_outlined,
                      size: 14,
                      color: DaylightThemeTokens.pipePrimary,
                    ),
                    label: const Text(
                      'Clean View',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: DaylightThemeTokens.textPrimary,
                      ),
                    ),
                    backgroundColor: DaylightThemeTokens.surfaceChip,
                    side: const BorderSide(
                      color: DaylightThemeTokens.pipePrimary,
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: controller.toggleCleanView,
                  ),
                  ActionChip(
                    avatar: Icon(
                      Icons.assignment_outlined,
                      size: 14,
                      color: state.isReportOpen
                          ? Colors.white
                          : DaylightThemeTokens.statusClosed,
                    ),
                    label: Text(
                      'Report (${InspectionReportData.findings.length})',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: state.isReportOpen
                            ? Colors.white
                            : DaylightThemeTokens.textPrimary,
                      ),
                    ),
                    backgroundColor: state.isReportOpen
                        ? DaylightThemeTokens.statusClosed
                        : DaylightThemeTokens.surfaceChip,
                    side: BorderSide(
                      color: DaylightThemeTokens.statusClosed
                          .withValues(alpha: 0.7),
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: controller.toggleReportDrawer,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Row 2: Search + Sheets BA-01..BA-09 + Revision
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 245,
                    height: 34,
                    child: TextField(
                      onChanged: controller.setSearchQuery,
                      style: const TextStyle(
                        color: DaylightThemeTokens.textPrimary,
                        fontSize: 12,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search tag (F-8014, MOV-8002, PUMP-A)',
                        hintStyle: const TextStyle(
                          color: DaylightThemeTokens.textMuted,
                          fontSize: 11,
                        ),
                        prefixIcon: const Icon(
                          Icons.search,
                          size: 16,
                          color: DaylightThemeTokens.textSecondary,
                        ),
                        filled: true,
                        fillColor: DaylightThemeTokens.surfaceSubtle,
                        contentPadding: EdgeInsets.zero,
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: DaylightThemeTokens.borderSubtle,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: DaylightThemeTokens.pipePrimary,
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 30,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: ChoiceChip(
                              label: const Text('ALL',
                                  style: TextStyle(fontSize: 10.5)),
                              selected: state.activeSheetId == null,
                              selectedColor: DaylightThemeTokens.pipePrimary
                                  .withValues(alpha: 0.16),
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) {
                                controller.setActiveSheet(null);
                                cameraController.fitToView();
                              },
                            ),
                          ),
                          for (final sheet in ArunTopologyData.sheets)
                            Padding(
                              padding: const EdgeInsets.only(right: 5),
                              child: Tooltip(
                                message:
                                    '${sheet.drawingNumber}: ${sheet.title}',
                                child: ChoiceChip(
                                  label: Text(
                                    sheet.sheetId,
                                    style: const TextStyle(fontSize: 10.5),
                                  ),
                                  selected:
                                      state.activeSheetId == sheet.sheetId,
                                  selectedColor: DaylightThemeTokens.pipePrimary
                                      .withValues(alpha: 0.16),
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (_) {
                                    controller.setActiveSheet(sheet.sheetId);
                                    cameraController.flyTo(
                                      sheet.focusMm,
                                      sheet.recommendedZoom,
                                    );
                                  },
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  DropdownButton<RevisionCode>(
                    value: state.selectedRevision,
                    dropdownColor: DaylightThemeTokens.surfaceHud,
                    underline: const SizedBox.shrink(),
                    isDense: true,
                    style: const TextStyle(
                      color: DaylightThemeTokens.pipePrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    items: RevisionCode.values
                        .map((r) =>
                            DropdownMenuItem(value: r, child: Text(r.label)))
                        .toList(),
                    onChanged: (r) {
                      if (r != null) controller.setRevision(r);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        // Layer Manager + Quick Jump Breadcrumbs
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final layer in MapLayerType.values)
                FilterChip(
                  label: Text(layer.label,
                      style: const TextStyle(fontSize: 10.5)),
                  selected: state.visibleLayers.contains(layer),
                  onSelected: (_) => controller.toggleLayer(layer),
                  selectedColor:
                      DaylightThemeTokens.pipePrimary.withValues(alpha: 0.16),
                  backgroundColor: DaylightThemeTokens.surfaceHud,
                  checkmarkColor: DaylightThemeTokens.pipePrimary,
                  side:
                      const BorderSide(color: DaylightThemeTokens.borderSubtle),
                  labelStyle: const TextStyle(
                    color: DaylightThemeTokens.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              const SizedBox(width: 6),
              _QuickJumpChip(
                label: 'F-8014 / F-8015',
                onTap: () => cameraController.flyTo(
                    const Offset(725000, 110000), 0.0028),
              ),
              _QuickJumpChip(
                label: 'Metering Skid',
                onTap: () => cameraController.flyTo(
                    const Offset(725000, 210000), 0.0030),
              ),
              _QuickJumpChip(
                label: 'Pump A / B',
                onTap: () => cameraController.flyTo(
                    const Offset(762000, 212000), 0.0034),
              ),
              _QuickJumpChip(
                label: 'Berth-2 Area',
                onTap: () => cameraController.flyTo(
                    const Offset(2380000, 580000), 0.0020),
              ),
            ],
          ),
        ),
        if (matches.isNotEmpty)
          Container(
            width: 310,
            margin: const EdgeInsets.only(left: 12, top: 8),
            decoration: BoxDecoration(
              color: DaylightThemeTokens.surfaceHud,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: DaylightThemeTokens.borderSubtle),
              boxShadow: DaylightThemeTokens.hudShadow,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: matches.take(5).map((m) {
                return ListTile(
                  dense: true,
                  title: Text(
                    m.tag,
                    style: const TextStyle(
                      color: DaylightThemeTokens.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'monospace',
                    ),
                  ),
                  subtitle: Text(
                    m.subtitle,
                    style: const TextStyle(
                      color: DaylightThemeTokens.textSecondary,
                      fontSize: 10.5,
                    ),
                  ),
                  onTap: () {
                    controller.selectHit(m.hit);
                    controller.setSearchQuery('');
                    cameraController.flyTo(m.targetMm, 0.0024);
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

class _QuickJumpChip extends StatelessWidget {
  const _QuickJumpChip({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: const Icon(
        Icons.my_location,
        size: 13,
        color: DaylightThemeTokens.pipeActiveAlt,
      ),
      label: Text(
        label,
        style: const TextStyle(
          color: DaylightThemeTokens.textPrimary,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      backgroundColor: DaylightThemeTokens.surfaceSubtle,
      side: const BorderSide(color: DaylightThemeTokens.borderSubtle),
      visualDensity: VisualDensity.compact,
      onPressed: onTap,
    );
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
