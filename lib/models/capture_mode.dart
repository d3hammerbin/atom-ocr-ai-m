/// Modos de captura disponibles para documentos
enum CaptureMode {
  /// Captura automática con detección de bordes
  automatic('Automático'),
  
  /// Captura manual por el usuario
  manual('Manual'),
  
  /// Captura con asistencia de guías visuales
  guided('Guiado');

  const CaptureMode(this.displayName);
  
  /// Nombre para mostrar en la UI
  final String displayName;
  
  /// Descripción del modo de captura
  String get description {
    switch (this) {
      case CaptureMode.automatic:
        return 'La aplicación detecta automáticamente los bordes del documento y captura cuando esté correctamente alineado';
      case CaptureMode.manual:
        return 'Toca el botón de captura cuando el documento esté correctamente posicionado';
      case CaptureMode.guided:
        return 'Sigue las guías visuales en pantalla para posicionar correctamente el documento';
    }
  }
  
  /// Configuración específica para cada modo
  Map<String, dynamic> get config {
    switch (this) {
      case CaptureMode.automatic:
        return {
          'edge_detection': true,
          'auto_capture_delay': 2000, // ms
          'stability_threshold': 0.95,
          'min_document_area': 0.3,
          'max_document_area': 0.9,
          'corner_detection': true,
          'blur_detection': true,
          'lighting_check': true,
        };
      case CaptureMode.manual:
        return {
          'edge_detection': false,
          'show_guidelines': true,
          'show_capture_button': true,
          'preview_overlay': true,
          'focus_assistance': true,
        };
      case CaptureMode.guided:
        return {
          'edge_detection': true,
          'show_guidelines': true,
          'show_alignment_grid': true,
          'corner_indicators': true,
          'distance_guidance': true,
          'angle_guidance': true,
          'lighting_guidance': true,
          'auto_capture_when_aligned': true,
        };
    }
  }
  
  /// Indica si el modo requiere intervención del usuario
  bool get requiresUserAction {
    switch (this) {
      case CaptureMode.automatic:
        return false;
      case CaptureMode.manual:
      case CaptureMode.guided:
        return true;
    }
  }
  
  /// Tiempo de espera antes de la captura automática (en ms)
  int get autoCaptureDelay {
    switch (this) {
      case CaptureMode.automatic:
        return 2000;
      case CaptureMode.guided:
        return 1500;
      case CaptureMode.manual:
        return 0; // Sin captura automática
    }
  }
  
  /// Nivel de asistencia visual proporcionado
  int get assistanceLevel {
    switch (this) {
      case CaptureMode.automatic:
        return 1; // Mínima asistencia
      case CaptureMode.manual:
        return 2; // Asistencia básica
      case CaptureMode.guided:
        return 3; // Máxima asistencia
    }
  }
}