import 'dart:ui' as ui;

/// Loads and caches the Impeller/SkSL GLSL FragmentProgram for animated
/// pipeline fluid flow, with safe fallback when shaders are unavailable.
class PipelineShaderLoader {
  PipelineShaderLoader._();

  static ui.FragmentProgram? _program;
  static bool _attempted = false;

  static ui.FragmentProgram? get program => _program;

  static Future<ui.FragmentProgram?> load() async {
    if (_attempted) return _program;
    _attempted = true;
    try {
      _program = await ui.FragmentProgram.fromAsset(
        'assets/shaders/pipeline_flow.frag',
      );
    } catch (_) {
      _program = null;
    }
    return _program;
  }
}
