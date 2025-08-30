import 'dart:convert';

/// Modelo para logs de exportación
class ExportLog {
  final String id;
  final int exportTimestamp;
  final List<String> recordIds;
  final String exportFormat;
  final String? filePath;
  final int? fileSize;
  final String? checksum;
  final int createdAt;

  ExportLog({
    required this.id,
    required this.exportTimestamp,
    required this.recordIds,
    required this.exportFormat,
    this.filePath,
    this.fileSize,
    this.checksum,
    required this.createdAt,
  });

  /// Crea una instancia desde un mapa (base de datos)
  factory ExportLog.fromMap(Map<String, dynamic> map) {
    return ExportLog(
      id: map['id'] as String,
      exportTimestamp: map['export_timestamp'] as int,
      recordIds: (json.decode(map['record_ids'] as String) as List<dynamic>)
          .cast<String>(),
      exportFormat: map['export_format'] as String,
      filePath: map['file_path'] as String?,
      fileSize: map['file_size'] as int?,
      checksum: map['checksum'] as String?,
      createdAt: map['created_at'] as int,
    );
  }

  /// Convierte a mapa para almacenamiento en base de datos
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'export_timestamp': exportTimestamp,
      'record_ids': json.encode(recordIds),
      'export_format': exportFormat,
      'file_path': filePath,
      'file_size': fileSize,
      'checksum': checksum,
      'created_at': createdAt,
    };
  }

  /// Crea una copia con campos modificados
  ExportLog copyWith({
    String? id,
    int? exportTimestamp,
    List<String>? recordIds,
    String? exportFormat,
    String? filePath,
    int? fileSize,
    String? checksum,
    int? createdAt,
  }) {
    return ExportLog(
      id: id ?? this.id,
      exportTimestamp: exportTimestamp ?? this.exportTimestamp,
      recordIds: recordIds ?? this.recordIds,
      exportFormat: exportFormat ?? this.exportFormat,
      filePath: filePath ?? this.filePath,
      fileSize: fileSize ?? this.fileSize,
      checksum: checksum ?? this.checksum,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  /// Convierte a JSON para exportación
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'export_timestamp': exportTimestamp,
      'record_ids': recordIds,
      'export_format': exportFormat,
      'file_path': filePath,
      'file_size': fileSize,
      'checksum': checksum,
      'created_at': createdAt,
    };
  }

  /// Crea una instancia desde JSON
  factory ExportLog.fromJson(Map<String, dynamic> json) {
    return ExportLog(
      id: json['id'] as String,
      exportTimestamp: json['export_timestamp'] as int,
      recordIds: (json['record_ids'] as List<dynamic>).cast<String>(),
      exportFormat: json['export_format'] as String,
      filePath: json['file_path'] as String?,
      fileSize: json['file_size'] as int?,
      checksum: json['checksum'] as String?,
      createdAt: json['created_at'] as int,
    );
  }

  /// Obtiene la fecha de exportación
  DateTime get exportDate => DateTime.fromMillisecondsSinceEpoch(exportTimestamp);

  /// Obtiene la fecha de creación del log
  DateTime get createdDate => DateTime.fromMillisecondsSinceEpoch(createdAt);

  /// Obtiene el número de registros exportados
  int get recordCount => recordIds.length;

  /// Obtiene el tamaño del archivo en formato legible
  String get fileSizeFormatted {
    if (fileSize == null) return 'Desconocido';
    
    final size = fileSize!;
    if (size < 1024) return '${size}B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)}KB';
    if (size < 1024 * 1024 * 1024) return '${(size / (1024 * 1024)).toStringAsFixed(1)}MB';
    return '${(size / (1024 * 1024 * 1024)).toStringAsFixed(1)}GB';
  }

  /// Verifica si el archivo de exportación existe
  bool get hasFile => filePath != null && filePath!.isNotEmpty;

  /// Obtiene el nombre del archivo sin la ruta
  String? get fileName {
    if (filePath == null) return null;
    return filePath!.split('/').last;
  }

  @override
  String toString() {
    return 'ExportLog(id: $id, format: $exportFormat, records: $recordCount, size: $fileSizeFormatted)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ExportLog && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

/// Formatos de exportación soportados
class ExportFormat {
  static const String json = 'json';
  static const String pdf = 'pdf';
  static const String zip = 'zip';
  static const String encrypted = 'encrypted';
  static const String backup = 'backup';

  static const List<String> all = [
    json,
    pdf,
    zip,
    encrypted,
    backup,
  ];

  /// Obtiene el nombre legible del formato
  static String getDisplayName(String format) {
    switch (format) {
      case json:
        return 'JSON';
      case pdf:
        return 'PDF';
      case zip:
        return 'ZIP';
      case encrypted:
        return 'Archivo Cifrado';
      case backup:
        return 'Respaldo';
      default:
        return 'Desconocido';
    }
  }

  /// Obtiene la extensión de archivo para el formato
  static String getFileExtension(String format) {
    switch (format) {
      case json:
        return '.json';
      case pdf:
        return '.pdf';
      case zip:
        return '.zip';
      case encrypted:
        return '.enc';
      case backup:
        return '.bak';
      default:
        return '.dat';
    }
  }

  /// Verifica si el formato es válido
  static bool isValid(String format) {
    return all.contains(format);
  }

  /// Verifica si el formato requiere cifrado adicional
  static bool requiresEncryption(String format) {
    return format == encrypted || format == backup;
  }

  /// Obtiene el tipo MIME para el formato
  static String getMimeType(String format) {
    switch (format) {
      case json:
        return 'application/json';
      case pdf:
        return 'application/pdf';
      case zip:
        return 'application/zip';
      case encrypted:
      case backup:
        return 'application/octet-stream';
      default:
        return 'application/octet-stream';
    }
  }
}