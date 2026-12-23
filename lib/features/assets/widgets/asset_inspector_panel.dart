import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/topology_models.dart';
import '../../../data/datasources/arun_topology_data.dart';
import '../../map/spatial/spatial_index.dart';
import '../../map/state/digital_twin_state.dart';

class AssetInspectorPanel extends ConsumerWidget {
  const AssetInspectorPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(digitalTwinProvider);
    final hit = state.selectedHit;
    if (hit == null) return const SizedBox.shrink();

    final controller = ref.read(digitalTwinProvider.notifier);
    final telem = state.telemetry[hit.id];

    return Container(
      width: 340,
      margin: const EdgeInsets.only(top: 72, right: 16, bottom: 170),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xE60B1522),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF1E3A5F)),
        boxShadow: const [
          BoxShadow(color: Colors.black54, blurRadius: 18, offset: Offset(0, 6)),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.sensors, color: Color(0xFF22D3EE), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hit.tag,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white70, size: 18),
                  onPressed: () => controller.selectHit(null),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const Divider(color: Color(0xFF1E3A5F)),
            if (telem != null) ...[
              _TelemetryGrid(telem: telem),
              const SizedBox(height: 12),
            ],
            if (hit.kind == HitTargetKind.mov)
              _buildMovDetails(hit.id, state, controller)
            else if (hit.kind == HitTargetKind.pipeline)
              _buildPipelineDetails(hit.id, state)
            else
              _buildAssetDetails(hit.id, state),
          ],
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
        _InfoRow('Type', 'Motor Operated Valve (MOV)'),
        _InfoRow('Sheet', '67-NSI-${mov.sheetId}'),
        _InfoRow('Rating', mov.rating),
        _InfoRow('Status', mov.isOpen ? 'OPEN (100%)' : 'CLOSED (0%)'),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  mov.isOpen ? const Color(0xFF991B1B) : const Color(0xFF065F46),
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

  Widget _buildPipelineDetails(String id, DigitalTwinState state) {
    final pipe =
        ArunTopologyData.pipelines.where((p) => p.id == id).firstOrNull;
    if (pipe == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _InfoRow('Specification', pipe.spec),
        _InfoRow('Material', pipe.material),
        _InfoRow('Diameter', '${pipe.diameterInches.toStringAsFixed(0)}"'),
        _InfoRow('Length', state.distanceUnit.formatFromMm(pipe.lengthMm)),
        _InfoRow('Sheet', '67-NSI-${pipe.sheetId}'),
        _InfoRow('Service', pipe.fluidService),
        const SizedBox(height: 8),
        _RevisionHistoryBox(sheetId: pipe.sheetId),
        const SizedBox(height: 8),
        _ConnectedList(ids: pipe.connectedAssetIds),
      ],
    );
  }

  Widget _buildAssetDetails(String id, DigitalTwinState state) {
    final asset = ArunTopologyData.assets.where((a) => a.id == id).firstOrNull;
    if (asset == null) return const SizedBox.shrink();

    final geo = ArunTopologyData.geoCalibration.cadMmToLatLng(asset.positionMm);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _InfoRow('Asset Name', asset.name),
        _InfoRow('Category', asset.type.label),
        _InfoRow('Sheet', '67-NSI-${asset.sheetId}'),
        _InfoRow('Spec / Rating', asset.spec),
        _InfoRow(
          'Geo (Calibrated)',
          '${geo.lat.toStringAsFixed(4)}, ${geo.lng.toStringAsFixed(4)} (${geo.status})',
        ),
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
            ? const Color(0x44EF4444)
            : const Color(0xFF0F2032),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: telem.isAlarm ? const Color(0xFFEF4444) : const Color(0xFF1E3A5F),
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
              '⚠ ${telem.alarmMessage}',
              style: const TextStyle(
                color: Color(0xFFFCA5A5),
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
          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 9.5),
        ),
        Text(
          value,
          style: const TextStyle(
            color: Color(0xFF22D3EE),
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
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
            width: 105,
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: Colors.white, fontSize: 11.5),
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
            color: Color(0xFF94A3B8),
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        for (final rev in sheet.revisions)
          Text(
            '• ${rev.code.label} (${rev.date}) — ${rev.description} [${rev.by}]',
            style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11),
          ),
      ],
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
              backgroundColor: const Color(0xFF13293D),
              labelStyle: const TextStyle(color: Color(0xFF7DD3FC)),
              visualDensity: VisualDensity.compact,
            ),
          )
          .toList(),
    );
  }
}
