/// Tipos de documento soportados para captura y procesamiento
enum DocumentType {
  /// Credencial para Votar (INE/IFE)
  ine('INE/IFE'),
  
  /// Pasaporte mexicano
  passport('Pasaporte'),
  
  /// Licencia de conducir
  license('Licencia de Conducir'),
  
  /// Otros documentos
  other('Otro');

  const DocumentType(this.displayName);
  
  /// Nombre para mostrar en la UI
  final String displayName;
  
  /// Indica si el documento requiere captura de ambos lados
  bool get requiresBothSides {
    switch (this) {
      case DocumentType.ine:
      case DocumentType.license:
        return true;
      case DocumentType.passport:
      case DocumentType.other:
        return false;
    }
  }
  
  /// Obtiene el template de procesamiento OCR asociado
  String get templatePath {
    switch (this) {
      case DocumentType.ine:
        return 'assets/templates/ine_template.json';
      case DocumentType.passport:
        return 'assets/templates/passport_template.json';
      case DocumentType.license:
        return 'assets/templates/license_template.json';
      case DocumentType.other:
        return 'assets/templates/generic_template.json';
    }
  }
  
  /// Obtiene la configuración de OCR específica para el documento
  Map<String, dynamic> get ocrConfig {
    switch (this) {
      case DocumentType.ine:
        return {
          'languages': ['spa', 'eng'],
          'confidence_threshold': 70,
          'preprocessing': {
            'enhance_contrast': true,
            'denoise': true,
            'correct_skew': true,
          },
          'regions': {
            'front': ['name', 'address', 'birth_date', 'curp', 'voter_key'],
            'back': ['qr_code', 'mrz_lines'],
          },
        };
      case DocumentType.passport:
        return {
          'languages': ['spa', 'eng'],
          'confidence_threshold': 80,
          'preprocessing': {
            'enhance_contrast': true,
            'denoise': false,
            'correct_skew': true,
          },
          'regions': {
            'front': ['mrz_lines', 'personal_data'],
          },
        };
      case DocumentType.license:
        return {
          'languages': ['spa'],
          'confidence_threshold': 75,
          'preprocessing': {
            'enhance_contrast': true,
            'denoise': true,
            'correct_skew': true,
          },
          'regions': {
            'front': ['name', 'license_number', 'expiry_date'],
            'back': ['restrictions', 'endorsements'],
          },
        };
      case DocumentType.other:
        return {
          'languages': ['spa', 'eng'],
          'confidence_threshold': 60,
          'preprocessing': {
            'enhance_contrast': false,
            'denoise': false,
            'correct_skew': false,
          },
          'regions': {},
        };
    }
  }
}