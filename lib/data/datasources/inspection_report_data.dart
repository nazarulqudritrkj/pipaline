import '../../core/models/inspection_report_models.dart';

/// Official inspection findings digitized from:
/// Report No: 001/PGE-NSI/AS-RE/XII/2026 (Date: 31 Desember 2026, 4 Pages, 52 Items)
/// PT. PEMA GLOBAL ENERGI · PT. PERTA ARUN GAS · PT. NUSANTARA SERTIFIKASI INDONESIA
class InspectionReportData {
  static const String _recPaint =
      'Re-sandblasting dan apply painting (Primer Coat, Second Coat dan Top Coat)';
  static const String _recPaintWrap =
      'Re-sandblasting dan apply painting (Primer Coat, Second Coat dan Top Coat), dan Wrapping Ulang';

  static const String _findSurface =
      'Ditemukan beberapa korosi ringan di bagian surface pipa dan painting yang sudah mengelupas';
  static const String _findFlange =
      'Ditemukan beberapa korosi ringan pada bagian flange, bolts/nuts dan painting yang sudah mengelupas';
  static const String _findWrapping =
      'Ditemukan beberapa korosi ringan di surface pipa dan wrapping rusak atau sudah mengelupas';

  static const InspectionReportMetadata metadata = InspectionReportMetadata(
    reportNo: '001/PGE-NSI/AS-RE/XII/2026',
    date: '31 Desember 2026',
    title:
        'Report Assessment Aspek Piping Pada System Penunjang Emergency Storage Tank F-8014 Dan F-8015',
    location: 'Kilang Arun, Lhokseumawe - Aceh, Indonesia',
    totalPages: 4,
    companies: [
      'PT. PEMA GLOBAL ENERGI',
      'PT. PERTA ARUN GAS',
      'PT. NUSANTARA SERTIFIKASI INDONESIA',
    ],
  );

  static final List<InspectionFinding> findings = _buildAllFindings();

  static List<InspectionFinding> _buildAllFindings() {
    final items = <InspectionFinding>[
      // Page 1, No. 1: 12"-IC-0716 PC12EC-CL. EL 101.792
      const InspectionFinding(
        no: 1,
        pageNo: 1,
        pipelineId: 'PIPE-IC-0716',
        pipeLineNo: '12"-IC-0716-PC12EC',
        area: 'CL. EL 101.792',
        inspectionPerformed: 'Visual & UTM',
        finding: _findSurface,
        recommendation: _recPaint,
        category: FindingCategory.surfaceCorrosion,
      ),
      // Page 1, No. 2: OF-65110-16"-HLP31-1 Area Berth 2 (Flange, bolts/nuts)
      const InspectionFinding(
        no: 2,
        pageNo: 1,
        pipelineId: 'PIPE-OF-65110-BA09',
        pipeLineNo: 'OF-65110-16"-HLP31-1',
        area: 'Area Berth 2',
        inspectionPerformed: 'Visual & UTM',
        finding: _findFlange,
        recommendation: _recPaint,
        category: FindingCategory.flangeCorrosion,
      ),
    ];

    // Page 1 (No. 3–13) & Page 2 (No. 14–20): OF-65110-16"-HLP31-1 Area Berth 2
    for (var no = 3; no <= 20; no++) {
      items.add(
        InspectionFinding(
          no: no,
          pageNo: no <= 13 ? 1 : 2,
          pipelineId: no <= 10
              ? 'PIPE-OF-65110-BA06'
              : no <= 15
                  ? 'PIPE-OF-65110-BA07'
                  : 'PIPE-OF-65110-BA08',
          pipeLineNo: 'OF-65110-16"-HLP31-1',
          area: 'Area Berth 2',
          inspectionPerformed: 'Visual & UTM',
          finding: _findSurface,
          recommendation: _recPaint,
          category: FindingCategory.surfaceCorrosion,
        ),
      );
    }

    // Page 2 (No. 21–23): OF-65110-16"-HLP31-1 Area SRU
    for (var no = 21; no <= 23; no++) {
      items.add(
        InspectionFinding(
          no: no,
          pageNo: 2,
          pipelineId: 'PIPE-OF-65110-BA05',
          pipeLineNo: 'OF-65110-16"-HLP31-1',
          area: 'Area SRU',
          inspectionPerformed: 'Visual & UTM',
          finding: _findSurface,
          recommendation: _recPaint,
          category: FindingCategory.surfaceCorrosion,
        ),
      );
    }

    // Page 2 (No. 24–26) & Page 3 (No. 27–38): PO-80246-24"-HWC-2 Area Unit 69
    for (var no = 24; no <= 38; no++) {
      items.add(
        InspectionFinding(
          no: no,
          pageNo: no <= 26 ? 2 : 3,
          pipelineId: 'PIPE-PO-80246',
          pipeLineNo: 'PO-80246-24"-HWC-2',
          area: 'Area Unit 69',
          inspectionPerformed: 'Visual & UTM',
          finding: _findSurface,
          recommendation: _recPaint,
          category: FindingCategory.surfaceCorrosion,
        ),
      );
    }

    // Page 3 (No. 39) & Page 4 (No. 40–41): PO-80246-24"-HWC-2 Area F-8014 (surface)
    for (var no = 39; no <= 41; no++) {
      items.add(
        InspectionFinding(
          no: no,
          pageNo: no == 39 ? 3 : 4,
          pipelineId: 'PIPE-PO-80246',
          pipeLineNo: 'PO-80246-24"-HWC-2',
          area: 'Area F-8014',
          inspectionPerformed: 'Visual & UTM',
          finding: _findSurface,
          recommendation: _recPaint,
          category: FindingCategory.surfaceCorrosion,
        ),
      );
    }

    // Page 4 (No. 42–43): PO-80246-24"-HWC-2 Area F-8014 (wrapping damaged)
    for (var no = 42; no <= 43; no++) {
      items.add(
        InspectionFinding(
          no: no,
          pageNo: 4,
          pipelineId: 'PIPE-PO-80246',
          pipeLineNo: 'PO-80246-24"-HWC-2',
          area: 'Area F-8014',
          inspectionPerformed: 'Visual & UTM',
          finding: _findWrapping,
          recommendation: _recPaintWrap,
          category: FindingCategory.wrappingDamaged,
        ),
      );
    }

    // Page 4 (No. 44–48): PO-80246-24"-HWC-2 Area F-8015 (surface)
    for (var no = 44; no <= 48; no++) {
      items.add(
        InspectionFinding(
          no: no,
          pageNo: 4,
          pipelineId: 'PIPE-PO-80246',
          pipeLineNo: 'PO-80246-24"-HWC-2',
          area: 'Area F-8015',
          inspectionPerformed: 'Visual & UTM',
          finding: _findSurface,
          recommendation: _recPaint,
          category: FindingCategory.surfaceCorrosion,
        ),
      );
    }

    // Page 4 (No. 49–52): PO-80246-24"-HWC-2 Area F-8015 (wrapping damaged)
    for (var no = 49; no <= 52; no++) {
      items.add(
        InspectionFinding(
          no: no,
          pageNo: 4,
          pipelineId: 'PIPE-PO-80246',
          pipeLineNo: 'PO-80246-24"-HWC-2',
          area: 'Area F-8015',
          inspectionPerformed: 'Visual & UTM',
          finding: _findWrapping,
          recommendation: _recPaintWrap,
          category: FindingCategory.wrappingDamaged,
        ),
      );
    }

    return items;
  }

  static List<InspectionFinding> findingsForLineTag(String lineTag) {
    return findings
        .where(
          (f) =>
              f.pipeLineNo.toLowerCase() == lineTag.toLowerCase() ||
              lineTag.toLowerCase().contains(f.pipeLineNo.toLowerCase()),
        )
        .toList();
  }

  static List<InspectionFinding> findingsForArea(String areaSubstring) {
    final q = areaSubstring.toLowerCase();
    return findings.where((f) => f.area.toLowerCase().contains(q)).toList();
  }

  static int get rewrappingCount =>
      findings.where((f) => f.needsRewrapping).length;

  static int get paintOnlyCount => findings.length - rewrappingCount;

  static int get flangeCount =>
      findings.where((f) => f.category == FindingCategory.flangeCorrosion).length;
}
