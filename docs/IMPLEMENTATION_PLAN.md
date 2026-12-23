# Implementation Plan & Developer Guide — Arun Refinery Digital Twin (F-8014 & F-8015)

Dokumen ini merangkum arsitektur **Daylight Engineering Cartography (Warm Alabaster Theme)**, kontrol navigasi **Zoom In / Zoom Out**, rendering **2.5D PBR-inspired Tanks & Multi-Layer Pipelines**, optimasi `ui.Picture` cache 60 FPS di Flutter Web, serta **Checklist QA Visual** dan **Saran Pengembang** untuk aplikasi `pipaline` berbasis dokumen rekayasa `PP Ass Dwgs-A4.pdf` (`67-NSI-BA-01` s.d. `67-NSI-BA-09`, Rev. 1).

---

## 1. Theme & Layout Spec (Daylight Engineering Cartography)

### Token Warna Terang ([daylight_theme.dart](file:///d:/Flutter/pipaline/lib/core/theme/daylight_theme.dart))
| Kategori | Token | Hex | Kegunaan |
| :--- | :--- | :--- | :--- |
| Kanvas Utama | `canvasBackground` / `canvasPaperTint` | `#F4F6F8` / `#EEF2F5` | Latar *warm alabaster / drafting paper* |
| Grid Koordinat | `gridMinor` / `gridMajor` | `#DCE3EA` / `#C5D0DC` | Grid 50 m & 200 m yang lembut di mata |
| Permukaan HUD | `surfaceHud` / `borderSubtle` | `#FFFFFF` (96%) / `#CBD5E1` | *Frosted off-white* panel, bayangan halus |
| Teks | `textPrimary` / `textSecondary` | `#0F172A` / `#475569` | Kontras tinggi tanpa silau |
| Geografi | `seaFill` / `seaStroke` | `#DCEEF7` / `#0284C7` | Area pantai & jetty `BERTH-2 AREA` |
| Sipil | `roadFill` / `dikeFill` | `#E2E8F0` / `#E5EAEF` | Koridor `ROAD` & *containment dike* tangki |
| Pipa Aktif | `pipePrimary` / `pipeActiveAlt` | `#0284C7` / `#059669` | Aliran utama (*cobalt* & *emerald*) |
| Pipa Khusus | `pipeSecondary` / `pipeCement` | `#475569` / `#0F766E` | Jalur sekunder & *cement-lined* `PO-80246` |
| Status | `statusOpen` / `statusClosed` / `statusAlarm` | `#059669` / `#D97706` / `#DC2626` | Status buka/tutup `MOV` & alarm/leak |

### Penataan HUD Tanpa Tumpang Tindih
- **Atas (`SheetNavigatorAndSearch`)**: Judul proyek, pencarian (`Search tag (F-8014, MOV-8002, PUMP-A)`), chip sheet `ALL`, `BA-01`–`BA-09`, dropdown `Rev. 0`/`Rev. 1`, serta baris *Layer Manager* + *Quick Jump Breadcrumbs* (`F-8014 / F-8015`, `Metering Skid`, `Pump A / B`, `Berth-2 Area`).
- **Kanan Tengah (`AssetInspectorPanel`)**: Margin atas `112 px` dan bawah `185 px` agar tidak menabrak *Top Bar* maupun *Zoom Cluster*.
- **Kiri Bawah (`_ScaleBarHud`)**: Skala dinamis (`mm`/`m`/`km`), indikator `LOD`, dan koordinat `WGS84 [placeholder/calibrated]`.
- **Kanan Bawah (`_RadarMinimap` + `_FloatingZoomCluster`)**: Minimap di `right: 78, bottom: 86` (bisa diklik & di-drag) terpisah bersih `12 px` dari *Floating Zoom Cluster* (`right: 16, bottom: 86`).
- **Bawah Penuh (`SimulationBar`)**: Dropdown skenario, `LIVE SCADA` / `REPLAY`, *timeline slider*, konversi satuan `mm`/`m`/`km`, dan toggle `High Visual` vs `CAD Crisp`.

### Audit Typo & Konsistensi UI
- Seluruh UI menggunakan Bahasa Inggris teknis yang konsisten.
- Semua tombol *icon* dilengkapi `Tooltip` penuh (`Zoom In (+)`, `Zoom Out (-)`, `Fit to View (0 / R)`, `1:1 CAD Inspection Scale`, `Close Inspector (Esc)`).
- Placeholder pencarian diperjelas: `Search tag (F-8014, MOV-8002, PUMP-A)`.
- Badge revisi (`Rev. 0`, `Rev. 1`), satuan (`mm`, `m`, `km`), dan status kalibrasi `[placeholder/calibrated]` tampil utuh tanpa terpotong.

---

## 2. Zoom & Camera Controller ([map_camera_controller.dart](file:///d:/Flutter/pipaline/lib/features/map/controllers/map_camera_controller.dart))

- **Cursor-Anchored Zoom (`zoomAtScreenPoint`)**: Titik koordinat dunia (`mm`) tepat di bawah kursor tetap diam saat pengguna memutar *mouse wheel* atau *pinch-to-zoom*.
- **Bounds Clamping**: Pergerakan kamera dibatasi pada `worldBoundsMm` (`-250 m` hingga `2,750 m` sumbu X, `-250 m` hingga `950 m` sumbu Y) agar peta tidak pernah hilang keluar layar.
- **Semantic LOD (`MapLodLevel`)**:
  - `far` (`zoom < 0.00060`): *polyline* bersih + node tangki & Berth-2.
  - `medium` (`0.00060 ≤ zoom < 0.00145`): panah arah aliran, flange ujung, label `MOV` & pompa, label jalan.
  - `near` (`zoom ≥ 0.00145`): label spesifikasi pipa, *support shoes*, *ladder/manway* tangki, `TP-01`–`TP-03`, dan konektor `POINT-A`–`POINT-F`.
- **Keyboard Shortcuts**: `+` (Zoom In), `-` (Zoom Out), `0` / `R` (Fit to View), `Esc` (Tutup Asset Inspector).

---

## 3. Realistic 2.5D Rendering & Web Performance Caching

- **`StaticLayerPictureCache`** di [pipeline_flow_painter.dart](file:///d:/Flutter/pipaline/lib/features/map/painters/pipeline_flow_painter.dart):
  - Merekam lapisan statis (garis pantai Berth-2, jalan `ROAD`, *bund dike* tangki, bayangan kontak pipa, casing putih, jaket *cement-lined*, bodi metalik + *specular highlight*, *flange*, *support shoes*, dan cangkang silinder tangki *radial gradient*) ke dalam `ui.Picture`.
  - Rebuild cache hanya saat `activeSheetId`, mode `High Visual`/`CAD Crisp`, `LOD`, atau *layer toggle* berubah.
  - Setiap frame 60 FPS hanya menganimasikan *inner flow core*, partikel aliran, rotasi/getar pompa, *gauge ring* level tangki, status `MOV`, dan *pulse ring* alarm.
- **Tangki Darurat `F-8014` & `F-8015`**: Gradasi radial baja (*painted steel*), *shadow* tenggara, *cone/floating roof* konsentris, *containment dike*, serta *manway/ladder* pada LOD `near`.
- **Pipa Multi-Layer**: Ketebalan proporsional terhadap diameter (`4"`, `12"`, `16"`, `20"`, `24"`, `42"`), *rounded elbows*, dan jaket ganda untuk jalur *cement lining* (`PO-80246-24"-HWC-2`).

---

## 4. Checklist QA Visual

- [x] Latar kanvas menggunakan *warm alabaster* (`#F4F6F8`/`#EEF2F5`) — bukan tema gelap.
- [x] *Floating Zoom Cluster* (`+`, `-`, `%`, `Fit to View`, `1:1 CAD Scale`) terpisah `12 px` dari *Radar Minimap*.
- [x] Minimap mendukung klik & *drag* untuk memindahkan *viewport*.
- [x] `AssetInspectorPanel` tidak menutupi *Top Command Bar* maupun *Zoom Cluster*.
- [x] Badge label tangki `F-8014` / `F-8015` berada di luar bodi tangki.
- [x] Jalur *cement-lined* (`PO-80246-24"-HWC-2`) dibedakan dengan casing ganda teal.
- [x] `flutter analyze` bersih (0 issue) dan `flutter test` lulus seluruhnya.

---

## 5. Saran Pengembangan Lanjutan

1. **Integrasi WebSocket SCADA Nyata**: Hubungkan `ScadaTelemetryDataSource` ke WebSocket / MQTT / OPC-UA gateway dengan *throttling* `250–500 ms` agar pembaruan ribuan tag tidak mengganggu animasi 60 FPS.
2. **Overlay PDF/SVG Referensi Teknis (`CAD Crisp` Mode)**: Tambahkan toggle opasitas untuk menampilkan raster/SVG dari lembar `67-NSI-BA-01..09` langsung di bawah *vector pipeline* untuk verifikasi *as-built*.
3. **Kalibrasi GCP RTK (4+ Titik)**: Tingkatkan `GeoCalibration` dari interpolasi linear 2 titik menjadi transformasi *Helmert 2D* / *affine* menggunakan koordinat survei lapangan nyata.
4. **Hover Tooltip Tanpa Rebuild Penuh**: Pisahkan `hoverHitProvider` dengan `ValueNotifier` pada lapisan overlay ringan agar *tooltip* hover mengikuti kursor tanpa memicu *rebuild* `SheetNavigatorAndSearch` atau `SimulationBar`.
5. **Web Wasm Production Build**: Gunakan `flutter build web --wasm` untuk deployment produksi guna mengurangi *jank* kompilasi shader dan mempercepat rendering `CanvasKit` di browser desktop modern.
