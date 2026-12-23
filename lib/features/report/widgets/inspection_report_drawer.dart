import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/inspection_report_models.dart';
import '../../../core/theme/daylight_theme.dart';
import '../../../core/theme/responsive_layout.dart';
import '../../../data/datasources/arun_topology_data.dart';
import '../../../data/datasources/inspection_report_data.dart';
import '../../map/controllers/map_camera_controller.dart';
import '../../map/spatial/spatial_index.dart';
import '../../map/state/digital_twin_state.dart';

enum _ReportFilter {
  all('ALL (52)'),
  of65110('OF-65110 (22)'),
  po80246('PO-80246 (29)'),
  ic0716('12"-IC-0716 (1)'),
  wrapping('Wrapping (6)');

  const _ReportFilter(this.label);
  final String label;
}

class InspectionReportDrawer extends ConsumerStatefulWidget {
  const InspectionReportDrawer({
    super.key,
    required this.cameraController,
  });

  final MapCameraController cameraController;

  @override
  ConsumerState<InspectionReportDrawer> createState() =>
      _InspectionReportDrawerState();
}

class _InspectionReportDrawerState
    extends ConsumerState<InspectionReportDrawer> {
  _ReportFilter _filter = _ReportFilter.all;

  List<InspectionFinding> get _filteredFindings {
    final all = InspectionReportData.findings;
    return switch (_filter) {
      _ReportFilter.all => all,
      _ReportFilter.of65110 =>
        all.where((f) => f.pipeLineNo.startsWith('OF-65110')).toList(),
      _ReportFilter.po80246 =>
        all.where((f) => f.pipeLineNo.startsWith('PO-80246')).toList(),
      _ReportFilter.ic0716 =>
        all.where((f) => f.pipeLineNo.startsWith('12"-IC-0716')).toList(),
      _ReportFilter.wrapping => all.where((f) => f.needsRewrapping).toList(),
    };
  }

  void _locateOnMap(InspectionFinding item) {
    final pipe = ArunTopologyData.pipelines
        .where((p) => p.id == item.pipelineId)
        .firstOrNull;
    if (pipe == null || pipe.pointsMm.isEmpty) return;

    final controller = ref.read(digitalTwinProvider.notifier);
    controller.setActiveSheet(null);
    controller.selectHit(
      HitTestResult(
        kind: HitTargetKind.pipeline,
        id: pipe.id,
        tag: pipe.lineTag,
        distanceMm: 0,
      ),
    );
    final midIdx = pipe.pointsMm.length ~/ 2;
    widget.cameraController.flyTo(pipe.pointsMm[midIdx], 0.0022);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(digitalTwinProvider);
    if (!state.isReportOpen || state.isCleanView) return const SizedBox.shrink();

    final controller = ref.read(digitalTwinProvider.notifier);
    final items = _filteredFindings;
    const meta = InspectionReportData.metadata;
    final layout = ResponsiveLayout.of(context);

    return Container(
      width: layout.reportDrawerWidth,
      margin: EdgeInsets.only(
        top: layout.topDrawerMargin,
        left: layout.isCompact ? 8 : 12,
        right: layout.isCompact ? 8 : 0,
        bottom: layout.isCompact ? 76 : 92,
      ),
      decoration: BoxDecoration(
        color: DaylightThemeTokens.surfaceHud,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: DaylightThemeTokens.borderSubtle),
        boxShadow: DaylightThemeTokens.hudShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
            child: Row(
              children: [
                const Icon(
                  Icons.assignment_outlined,
                  color: DaylightThemeTokens.pipePrimary,
                  size: 19,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PIPING ASSESSMENT REPORT',
                        style: TextStyle(
                          color: DaylightThemeTokens.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        'No: 001/PGE-NSI/AS-RE/XII/2026 · 31 Des 2026',
                        style: TextStyle(
                          color: DaylightThemeTokens.textSecondary,
                          fontSize: 10.5,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close Report Drawer',
                  icon: const Icon(
                    Icons.close,
                    size: 18,
                    color: DaylightThemeTokens.textSecondary,
                  ),
                  onPressed: () => controller.setReportOpen(false),
                ),
              ],
            ),
          ),
          // Stakeholder bar
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: DaylightThemeTokens.surfaceSubtle,
            child: Text(
              meta.companies.join('  ·  '),
              style: const TextStyle(
                color: DaylightThemeTokens.textSecondary,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
          ),
          const Divider(height: 1),
          // KPI Summary Strip
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                _KpiBox('TOTAL', '${InspectionReportData.findings.length}',
                    DaylightThemeTokens.pipePrimary),
                const SizedBox(width: 8),
                _KpiBox('PAINT', '${InspectionReportData.paintOnlyCount}',
                    DaylightThemeTokens.statusOpen),
                const SizedBox(width: 8),
                _KpiBox('WRAP', '${InspectionReportData.rewrappingCount}',
                    DaylightThemeTokens.statusClosed),
                const SizedBox(width: 8),
                _KpiBox('FLANGE', '${InspectionReportData.flangeCount}',
                    DaylightThemeTokens.statusAlarm),
              ],
            ),
          ),
          // Filter chips
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final f in _ReportFilter.values)
                  ChoiceChip(
                    label: Text(f.label, style: const TextStyle(fontSize: 10.5)),
                    selected: _filter == f,
                    selectedColor:
                        DaylightThemeTokens.pipePrimary.withValues(alpha: 0.16),
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          // Findings list
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(10),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = items[index];
                final badgeColor = item.needsRewrapping
                    ? DaylightThemeTokens.statusClosed
                    : item.category == FindingCategory.flangeCorrosion
                        ? DaylightThemeTokens.statusAlarm
                        : DaylightThemeTokens.pipePrimary;
                return Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: DaylightThemeTokens.surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: badgeColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              'No. ${item.no} · P.${item.pageNo}',
                              style: TextStyle(
                                color: badgeColor,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${item.pipeLineNo} (${item.area})',
                              style: const TextStyle(
                                color: DaylightThemeTokens.textPrimary,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'monospace',
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => _locateOnMap(item),
                            icon: const Icon(Icons.my_location, size: 13),
                            label: const Text('Locate',
                                style: TextStyle(fontSize: 10.5)),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.finding,
                        style: const TextStyle(
                          color: DaylightThemeTokens.textPrimary,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Rec: ${item.recommendation}',
                        style: const TextStyle(
                          color: DaylightThemeTokens.textSecondary,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _KpiBox extends StatelessWidget {
  const _KpiBox(this.label, this.value, this.color);

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 14,
                fontWeight: FontWeight.w800,
                fontFamily: 'monospace',
              ),
            ),
            Text(
              label,
              style: const TextStyle(
                color: DaylightThemeTokens.textSecondary,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
