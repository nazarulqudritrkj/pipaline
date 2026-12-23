import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/topology_models.dart';
import '../../../core/theme/daylight_theme.dart';
import '../../../core/theme/responsive_layout.dart';
import '../../../data/datasources/arun_topology_data.dart';
import '../../../data/datasources/inspection_report_data.dart';
import '../../map/spatial/spatial_index.dart';
import '../../map/state/digital_twin_state.dart';

class AssetInspectorPanel extends ConsumerWidget {
  const AssetInspectorPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(digitalTwinProvider);
    final hit = state.selectedHit;
    if (hit == null || state.isCleanView) return const SizedBox.shrink();

    final controller = ref.read(digitalTwinProvider.notifier);
    final telem = state.telemetry[hit.id];
    final layout = ResponsiveLayout.of(context);

    return Align(
      alignment:
          layout.isCompact ? Alignment.bottomCenter : Alignment.topRight,
      child: Container(
        width: layout.inspectorWidth,
        constraints: BoxConstraints(
          maxHeight: layout.isCompact
              ? layout.size.height * 0.48
              : layout.size.height - 290,
        ),
        margin: layout.isCompact
            ? const EdgeInsets.fromLTRB(12, 0, 12, 74)
            : const EdgeInsets.only(top: 120, right: 16, bottom: 185),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: DaylightThemeTokens.surfaceHud,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: DaylightThemeTokens.borderSubtle),
          boxShadow: DaylightThemeTokens.hudShadow,
        ),
        child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.sensors,
                  color: DaylightThemeTokens.pipePrimary,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hit.tag,
                    style: const TextStyle(
                      color: DaylightThemeTokens.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                Tooltip(
                  message: 'Close Inspector (Esc)',
                  child: IconButton(
                    icon: const Icon(
                      Icons.close,
                      color: DaylightThemeTokens.textSecondary,
                      size: 18,
                    ),
                    onPressed: () => controller.selectHit(null),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ),
              ],
            ),
            const Divider(color: DaylightThemeTokens.borderSubtle),
            if (telem != null) ...[
              _TelemetryGrid(telem: telem),
              const SizedBox(height: 12),
            ],
            if (hit.kind == HitTargetKind.mov)
              _buildMovDetails(hit.id, state, controller)
            else if (hit.kind == HitTargetKind.pipeline)
              _buildPipelineDetails(hit.id, state, controller)
            else
              _buildAssetDetails(hit.id, controller),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildMovDetails(
    String id,
    DigitalTwinState state,
    DigitalTwinController controller,
  ) {
    final mov = state.movStates[id];
    if (mov == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _InfoRow('Type', 'Motor Operated Valve (MOV)'),
        _InfoRow('Sheet', '67-NSI-${mov.sheetId}'),
        _InfoRow('Rating', mov.rating),
        _InfoRow('Status', mov.isOpen ? 'OPEN (100%)' : 'CLOSED (0%)'),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: mov.isOpen
                  ? DaylightThemeTokens.statusClosed
                  : DaylightThemeTokens.statusOpen,
              foregroundColor: Colors.white,
            ),
            onPressed: () => controller.toggleMov(mov.id),
            icon: Icon(mov.isOpen ? Icons.lock : Icons.lock_open, size: 16),
            label: Text(mov.isOpen ? 'Command CLOSE MOV' : 'Command OPEN MOV'),
          ),
        ),
        const SizedBox(height: 10),
        _ConnectedList(ids: mov.connectedPipelineIds),
      ],
    );
  }

  Widget _buildPipelineDetails(
    String id,
    DigitalTwinState state,
    DigitalTwinController controller,
  ) {
    final pipe =
        ArunTopologyData.pipelines.where((p) => p.id == id).firstOrNull;
    if (pipe == null) return const SizedBox.shrink();
    final findings = InspectionReportData.findingsForLineTag(pipe.lineTag);
    final wrapCount = findings.where((f) => f.needsRewrapping).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _InfoRow('Specification', pipe.spec),
        _InfoRow('Material', pipe.material),
        _InfoRow('Diameter', '${pipe.diameterInches.toStringAsFixed(0)}"'),
        _InfoRow('Length', state.distanceUnit.formatFromMm(pipe.lengthMm)),
        _InfoRow('Sheet', '67-NSI-${pipe.sheetId}'),
        _InfoRow('Service', pipe.fluidService),
        if (findings.isNotEmpty) ...[
          const SizedBox(height: 8),
          _InspectionSummaryBox(
            count: findings.length,
            wrapCount: wrapCount,
            onOpenReport: () => controller.setReportOpen(true),
          ),
        ],
        const SizedBox(height: 8),
        _RevisionHistoryBox(sheetId: pipe.sheetId),
        const SizedBox(height: 8),
        _ConnectedList(ids: pipe.connectedAssetIds),
      ],
    );
  }

  Widget _buildAssetDetails(String id, DigitalTwinController controller) {
    final asset = ArunTopologyData.assets.where((a) => a.id == id).firstOrNull;
    if (asset == null) return const SizedBox.shrink();

    final geo = ArunTopologyData.geoCalibration.cadMmToLatLng(asset.positionMm);
    final findings = InspectionReportData.findingsForArea(asset.tag);
    final wrapCount = findings.where((f) => f.needsRewrapping).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _InfoRow('Asset Name', asset.name),
        _InfoRow('Category', asset.type.label),
        _InfoRow('Sheet', '67-NSI-${asset.sheetId}'),
        _InfoRow('Specification', asset.spec),
        _InfoRow(
          'WGS84 (Calibrated)',
          '${geo.lat.toStringAsFixed(4)}, ${geo.lng.toStringAsFixed(4)} [${geo.status}]',
        ),
        if (findings.isNotEmpty) ...[
          const SizedBox(height: 8),
          _InspectionSummaryBox(
            count: findings.length,
            wrapCount: wrapCount,
            onOpenReport: () => controller.setReportOpen(true),
          ),
        ],
        const SizedBox(height: 8),
        _RevisionHistoryBox(sheetId: asset.sheetId),
        const SizedBox(height: 8),
        _ConnectedList(ids: asset.connectedPipelineIds),
      ],
    );
  }
}

class _TelemetryGrid extends StatelessWidget {
  const _TelemetryGrid({required this.telem});

  final TelemetrySnapshot telem;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: telem.isAlarm
            ? DaylightThemeTokens.statusAlarm.withValues(alpha: 0.08)
            : DaylightThemeTokens.surfaceSubtle,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: telem.isAlarm
              ? DaylightThemeTokens.statusAlarm.withValues(alpha: 0.6)
              : DaylightThemeTokens.borderSubtle,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _MetricTile('PRESSURE', '${telem.pressureBar.toStringAsFixed(1)} bar'),
              _MetricTile('FLOW', '${telem.flowRateM3h.toStringAsFixed(0)} m³/h'),
              _MetricTile('TEMP', '${telem.temperatureC.toStringAsFixed(1)} °C'),
            ],
          ),
          if (telem.alarmMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              'Alert: ${telem.alarmMessage}',
              style: const TextStyle(
                color: DaylightThemeTokens.statusAlarm,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: DaylightThemeTokens.textSecondary,
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: DaylightThemeTokens.pipePrimary,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: const TextStyle(
                color: DaylightThemeTokens.textSecondary,
                fontSize: 11.5,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: DaylightThemeTokens.textPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RevisionHistoryBox extends StatelessWidget {
  const _RevisionHistoryBox({required this.sheetId});

  final String sheetId;

  @override
  Widget build(BuildContext context) {
    final sheet = ArunTopologyData.sheets
        .where((s) => s.sheetId == sheetId)
        .firstOrNull;
    if (sheet == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'REVISION HISTORY',
          style: TextStyle(
            color: DaylightThemeTokens.textSecondary,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        for (final rev in sheet.revisions)
          Text(
            '• ${rev.code.label} (${rev.date}) — ${rev.description} [${rev.by}]',
            style: const TextStyle(
              color: DaylightThemeTokens.textPrimary,
              fontSize: 11,
            ),
          ),
      ],
    );
  }
}

class _InspectionSummaryBox extends StatelessWidget {
  const _InspectionSummaryBox({
    required this.count,
    required this.wrapCount,
    required this.onOpenReport,
  });

  final int count;
  final int wrapCount;
  final VoidCallback onOpenReport;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: DaylightThemeTokens.statusClosed.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: DaylightThemeTokens.statusClosed.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.assignment_late_outlined,
            color: DaylightThemeTokens.statusClosed,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count Inspection Finding${count > 1 ? 's' : ''}',
                  style: const TextStyle(
                    color: DaylightThemeTokens.textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  wrapCount > 0
                      ? 'Includes $wrapCount damaged wrapping item(s)'
                      : 'Surface corrosion & peeling paint (Visual & UTM)',
                  style: const TextStyle(
                    color: DaylightThemeTokens.textSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onOpenReport,
            child: const Text('View', style: TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );
  }
}

class _ConnectedList extends StatelessWidget {
  const _ConnectedList({required this.ids});

  final List<String> ids;

  @override
  Widget build(BuildContext context) {
    if (ids.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: ids
          .map(
            (id) => Chip(
              label: Text(id, style: const TextStyle(fontSize: 10.5)),
              backgroundColor: DaylightThemeTokens.surfaceChip,
              side: const BorderSide(color: DaylightThemeTokens.borderSubtle),
              labelStyle: const TextStyle(
                color: DaylightThemeTokens.pipePrimary,
                fontWeight: FontWeight.w600,
              ),
              visualDensity: VisualDensity.compact,
            ),
          )
          .toList(),
    );
  }
}
