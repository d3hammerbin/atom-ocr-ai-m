/// Formatos de exportación soportados
enum ExportFormat {
  /// Exportación en formato JSON
  json('JSON'),
  
  /// Exportación en formato PDF
  pdf('PDF'),
  
  /// Exportación en formato ZIP comprimido
  zip('ZIP'),
  
  /// Exportación cifrada con AES
  encrypted('Cifrado'),
  
  /// Exportación de respaldo completo
  backup('Respaldo');

  const ExportFormat(this.displayName);
  
  /// Nombre para mostrar en la UI
  final String displayName;
  
  /// Convierte a string para almacenamiento
  @override
  String toString() {
    return name;
  }
  
  /// Crea desde string
  static ExportFormat fromString(String value) {
    switch (value.toLowerCase()) {
      case 'json':
        return ExportFormat.json;
      case 'pdf':
        return ExportFormat.pdf;
      case 'zip':
        return ExportFormat.zip;
      case 'encrypted':
        return ExportFormat.encrypted;
      case 'backup':
        return ExportFormat.backup;
      default:
        throw ArgumentError('Formato de exportación no válido: $value');
    }
  }
  
  /// Obtiene todos los formatos disponibles
  static List<ExportFormat> get all => ExportFormat.values;
  
  /// Verifica si un formato es válido
  static bool isValid(String format) {
    try {
      fromString(format);
      return true;
    } catch (e) {
      return false;
    }
  }
}