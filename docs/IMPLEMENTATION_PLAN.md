# Implementation Plan & Developer Guide — Arun Refinery Digital Twin (F-8014 & F-8015)

Dokumen ini merangkum arsitektur, skema data, implementasi inti, strategi optimasi Web (Wasm/CanvasKit), serta saran pengembangan lanjutan untuk aplikasi **Interactive Digital Twin Industri Oil & Gas** berbasis dokumen rekayasa `PP Ass Dwgs-A4.pdf` (*General Layout for Emergency Storage Tank F-8014 & F-8015 di Kilang Arun*, Drawing No. `67-NSI-BA-01` s.d. `67-NSI-BA-09`, Rev. 1).

---

## 1. Arsitektur & State Management

### Struktur Modular
```text
lib/
├── core/
│   ├── models/
│   │   ├── topology_models.dart      # Sheet, Connector, Pipeline, MOV, Asset, Telemetry
│   │   └── unit_system.dart          # Konversi mm/m/km & GCP GeoCalibration (placeholder/calibrated)
│   └── shaders/
│       └── pipeline_shader_loader.dart
├── data/
│   └── datasources/
│       ├── arun_topology_data.dart   # Topologi 9 sheet BA-01..BA-09, MOV, pipa, tangki, road
│       └── scada_telemetry_datasource.dart
├── features/
│   ├── assets/widgets/
│   │   └── asset_inspector_panel.dart
│   ├── map/
│   │   ├── painters/pipeline_flow_painter.dart
│   │   ├── spatial/spatial_index.dart
│   │   ├── state/digital_twin_state.dart
│   │   └── widgets/
│   │       ├── interactive_map_canvas.dart
│   │       └── sheet_navigator_and_search.dart
│   └── simulation/widgets/
│       └── simulation_bar.dart
└── main.dart
assets/
└── shaders/
    └── pipeline_flow.frag            # GLSL Fragment Shader (Impeller / CanvasKit)
```

### State Management (Riverpod) & Spatial Indexing
- **`DigitalTwinController` (`StateNotifierProvider`)**: Mengelola state terpusat untuk filter sheet (`BA-01`..`BA-09`), revisi (`Rev. 0` / `Rev. 1`), satuan (`mm` / `m` / `km`), mode performa (`High Visual` vs `CAD Vector`), visibilitas layer, status buka/tutup `MOV`, skenario simulasi, dan *timeline scrubber* (`LIVE SCADA` vs `REPLAY`).
- **`SpatialGridIndex`**: Indeks grid seragam berbasis koordinat dunia CAD (`mm`, ukuran sel default `100,000 mm = 100 m`). Memberikan *lookup* rata-rata $O(1)$ untuk *hit-testing* dengan prioritas bertingkat: **MOV** $\rightarrow$ **Asset (Tank/Pump/Skid/Berth/TP)** $\rightarrow$ **Polyline Pipa**.

---

## 2. Skema Data JSON & Dart Models

Semua dimensi mempertahankan satuan asli gambar (`mm`) sesuai *Note 1* pada PDF (`ALL DIMENSION ARE IN MILLIMETERS UNLESS OTHERWISE NOTED`), dengan konversi dinamis ke `m` dan `km` di UI. Koordinat geografis aktual yang tidak tercantum pada PDF ditandai eksplisit sebagai `placeholder/calibrated` menggunakan `GeoCalibration` berbasis dua *Ground Control Points* (`GCP-01` di Area Tangki `F-8014/F-8015` dan `GCP-02` di `BERTH-2 AREA`).

### Contoh Skema JSON Kontrak SCADA / Topologi
```json
{
  "metadata": {
    "project": "Emergency Storage Tank F-8014 & F-8015 - Kilang Arun",
    "unit": "mm",
    "geoStatus": "placeholder/calibrated",
    "gcps": [
      { "id": "GCP-01", "cadMm": [720000, 120000], "lat": 5.2261, "lng": 97.0812 },
      { "id": "GCP-02", "cadMm": [2380000, 620000], "lat": 5.2385, "lng": 97.0948 }
    ]
  },
  "sheets": [
    {
      "sheetId": "BA-04",
      "drawingNumber": "67-NSI-BA-04",
      "revisions": [
        { "code": "Rev. 0", "date": "02/11/26", "description": "ISSUED FOR APPROVAL" },
        { "code": "Rev. 1", "date": "15/12/26", "description": "ISSUED FOR COMMENT" }
      ],
      "connectors": ["CONT. TO 67-NSI-BA-03", "CONT. TO 67-NSI-BA-05"]
    }
  ],
  "pipelines": [
    {
      "id": "PIPE-OF-65110-BA04",
      "lineTag": "OF-65110-16\"-HLP31-1",
      "material": "A106-B SMLS SCH.30 BE",
      "diameterInches": 16,
      "lengthMm": 290000,
      "upstreamMovIds": ["MOV-6501", "MOV-8019", "MOV-8020"],
      "pointsMm": [[580000, 175000], [870000, 175000]]
    }
  ],
  "telemetry": {
    "assetId": "PIPE-OF-65110-BA04",
    "pressureBar": 10.1,
    "temperatureC": 38.5,
    "flowRateM3h": 460.0,
    "flowReversed": false,
    "isAlarm": false
  }
}
```

---

## 3. Implementasi Kode Inti

Komponen inti yang sudah diimplementasikan dan terverifikasi:
1. **`InteractiveMapCanvas`** (`lib/features/map/widgets/interactive_map_canvas.dart`):
   - *Pan/zoom* 60 FPS menggunakan `Listener` (*mouse wheel*) + `GestureDetector` (*pinch/drag*), animasi *smooth fly-to* (`AnimationController` + `Curves.easeInOutCubic`), *Radar Minimap* interaktif (klik untuk lompat lokasi), dan *Scale Bar + WGS84 Calibrated HUD*.
2. **`PipelineFlowPainter`** (`lib/features/map/painters/pipeline_flow_painter.dart`):
   - Merender grid koordinat, kontur pantai/jetty Berth-2, jalan (`ROAD W-1216.500`, `W-1101.000`, `W-1025.300`, `W-156.300`), *heatmap* tekanan, pipa dengan partikel aliran berarah + GLSL *FragmentShader* (`assets/shaders/pipeline_flow.frag`), rotasi pompa (`PUMP-A/B`, `MP-IC-15A/B`), level tangki (`F-8014/8015`), status `MOV`, serta *pulse ring* alarm bertingkat.
   - Mendukung LOD (*Level of Detail*) label otomatis berdasarkan `zoom` dan *toggle* `High Visual` vs `CAD Vector`.
3. **`AssetInspectorPanel`** (`lib/features/assets/widgets/asset_inspector_panel.dart`):
   - Menampilkan detail tag, material/spesifikasi, koordinat terkalibrasi, *mock telemetry*, riwayat revisi `Rev. 0`/`Rev. 1`, tombol kendali buka/tutup MOV, dan *chip* jalur terhubung.
4. **`SheetNavigatorAndSearch` & `SimulationBar`**:
   - Navigasi sheet `BA-01` s.d. `BA-09`, pencarian instan tag, *Layer Manager*, serta simulasi *MOV Closure*, *Pump Trip*, *Emergency Routing -> F-8014/8015*, dan *Leak Alarm*.

---

## 4. Strategi Optimasi & Pengujian Web (Wasm / CanvasKit)

1. **Frame Budget 60 FPS (< 16.6 ms/frame)**:
   - Bungkus `CustomPaint` dengan `RepaintBoundary` agar *repaint* kanvas 60 FPS tidak memicu *relayout* HUD overlay (`SheetNavigatorAndSearch`, `AssetInspectorPanel`, `SimulationBar`).
   - Gunakan `SpatialGridIndex` untuk *hit-testing* instan tanpa iterasi seluruh segmen pipa.
   - Pisahkan `Engineering CAD` mode yang menonaktifkan shader, *glow*, dan partikel ketika dijalankan pada perangkat *low-end* atau saat inspeksi teknis presisi.
2. **Build Web Wasm & CanvasKit**:
   - Untuk performa terbaik di browser modern, build dengan:
     ```bash
     flutter build web --wasm
     ```
     atau fallback CanvasKit:
     ```bash
     flutter build web --release
     ```
3. **Pengujian**:
   - Unit test untuk konversi satuan `mm/m/km`, validasi `placeholder/calibrated` GCP, *hit-testing* `SpatialGridIndex`, dan propagasi penutupan `MOV` / skenario *Emergency Routing*.
   - Widget test memastikan seluruh HUD (`BA-01`..`BA-09`, `SCENARIO`, dan kanvas) ter-render tanpa error.

---

## 5. Saran Pengembang (Developer Recommendations)

1. **Integrasi SCADA Real-Time (WebSocket / OPC-UA / MQTT)**:
   - Ganti `ScadaTelemetryDataSource.computeSnapshot` dengan adapter WebSocket (`web_socket_channel`) atau gRPC-Web yang terhubung ke *historian* / SCADA gateway Kilang Arun, sambil mempertahankan model `TelemetrySnapshot` agar UI tidak berubah.
2. **Kalibrasi Geospasial Lapangan (Real GCP Survey)**:
   - Lakukan survei titik kontrol GPS presisi (RTK) pada minimal 4 titik fisik (misalnya pusat tangki `F-8014`, `F-8015`, `MOV-6501`, dan ujung jetty `BERTH-2 AREA`) untuk mengganti status `placeholder/calibrated` menjadi transformasi *affine* atau *Helmert 2D* yang akurat terhadap citra satelit/basemap.
3. **Overlay CAD DXF / PDF Vector Asli**:
   - Untuk mode `Engineering CAD`, pertimbangkan mengekspor layer vektor dari gambar asli `67-NSI-BA-01..09` ke format GeoJSON/SVG ringan agar detail dimensi minor, *tie-in elevation* (`CL. EL. 101.792`), dan simbol isometrik (`67-NSI-BL-0`, `20-AM-BL-02`) tampil setajam PDF aslinya.
4. **Simulasi Hidrolik Berbasis Fisika (Steady-State / Transient)**:
   - Saat ini propagasi aliran menggunakan logika topologi *upstream MOV* & skenario. Untuk akurasi *engineering*, hubungkan ke *solver* hidrolik (misalnya Darcy-Weisbach / EPANET-style *node-link solver* di backend atau isolate Dart) untuk menghitung *pressure drop* aktual sepanjang 2,222 km pipa `OF-65110-16"-HLP31-1`.
5. **Audit & Keamanan Operasional (RBAC)**:
   - Tombol `Command CLOSE/OPEN MOV` di `AssetInspectorPanel` wajib dilindungi otentikasi *Role-Based Access Control* (Operator vs Viewer) serta dialog konfirmasi ganda (*two-step interlock*) sebelum menghubungkan ke sistem kontrol fisik.
