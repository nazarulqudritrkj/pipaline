enum FindingCategory {
  surfaceCorrosion('Surface Corrosion & Peeling Paint'),
  flangeCorrosion('Flange & Bolts/Nuts Corrosion'),
  wrappingDamaged('Surface Corrosion & Damaged Wrapping');

  const FindingCategory(this.label);
  final String label;
}

class InspectionFinding {
  const InspectionFinding({
    required this.no,
    required this.pageNo,
    required this.pipelineId,
    required this.pipeLineNo,
    required this.area,
    required this.inspectionPerformed,
    required this.finding,
    required this.recommendation,
    required this.category,
  });

  final int no;
  final int pageNo;
  final String pipelineId;
  final String pipeLineNo;
  final String area;
  final String inspectionPerformed;
  final String finding;
  final String recommendation;
  final FindingCategory category;

  bool get needsRewrapping => category == FindingCategory.wrappingDamaged;
}

class InspectionReportMetadata {
  const InspectionReportMetadata({
    required this.reportNo,
    required this.date,
    required this.title,
    required this.location,
    required this.totalPages,
    required this.companies,
  });

  final String reportNo;
  final String date;
  final String title;
  final String location;
  final int totalPages;
  final List<String> companies;
}
