import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';
import 'package:path/path.dart' as path;
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import '../models/encrypted_record.dart';

import '../models/export_format.dart';
import 'crypto_service.dart';
import 'database_service.dart';
import 'keystore_service.dart';
import '../dao/export_log_dao.dart';

/// Servicio para exportación controlada y cifrada de documentos
/// Maneja la exportación segura con múltiples formatos y niveles de cifrado
class ExportService {
  static final ExportService _instance = ExportService._internal();
  factory ExportService() => _instance;
  ExportService._internal();

  late final CryptoService _cryptoService;
  late final DatabaseService _databaseService;
  late final ExportLogDao _exportLogDao;

  bool _isInitialized = false;
  final Map<String, ExportSession> _activeSessions = {};

  /// Inicializa el servicio de exportación
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      // Inicializar servicios base
      _databaseService = DatabaseService();
      await _databaseService.initialize();
      
      // Inicializar servicio de criptografía
      final keystoreService = KeystoreService();
      
      // Verificar si las claves RSA existen, si no, generarlas
      final keysExist = await keystoreService.areKeysGenerated();
      if (!keysExist) {
        await keystoreService.generateRSAKeyPair();
      }
      
      _cryptoService = CryptoService(keystoreService);
      
      // Inicializar DAOs
      _exportLogDao = ExportLogDao(_databaseService, _cryptoService);
      
      _isInitialized = true;
    } catch (e) {
      throw ExportException('Error inicializando servicio de exportación: $e');
    }
  }

  /// Inicia una nueva sesión de exportación
  Future<String> startExportSession({
    required List<String> recordIds,
    required ExportFormat format,
    required ExportSecurity security,
    String? password,
    Map<String, dynamic>? metadata,
  }) async {
    if (!_isInitialized) {
      throw ExportException('Servicio no inicializado');
    }

    // Validar registros
    final records = <EncryptedRecord>[];
    for (final id in recordIds) {
      final record = await _databaseService.getEncryptedRecord(id);
      if (record == null) {
        throw ExportException('Registro no encontrado: $id');
      }
      records.add(record);
    }

    // Validar seguridad
    if (security == ExportSecurity.passwordProtected && 
        (password == null || password.isEmpty)) {
      throw ExportException('Contraseña requerida para exportación protegida');
    }

    final sessionId = _generateSessionId();
    final session = ExportSession(
      id: sessionId,
      records: records,
      format: format,
      security: security,
      password: password,
      metadata: metadata ?? {},
      createdAt: DateTime.now(),
    );

    _activeSessions[sessionId] = session;
    return sessionId;
  }

  /// Ejecuta la exportación
  Future<ExportResult> executeExport({
    required String sessionId,
    required String outputPath,
    bool includeMetadata = true,
    bool includeImages = true,
    bool compressOutput = true,
  }) async {
    final session = _activeSessions[sessionId];
    if (session == null) {
      throw ExportException('Sesión de exportación no encontrada: $sessionId');
    }

    try {
      session.status = ExportStatus.processing;
      
      // 1. Preparar datos para exportación
      final exportData = await _prepareExportData(
        session.records,
        includeMetadata: includeMetadata,
        includeImages: includeImages,
      );

      // 2. Generar archivo según formato
      Uint8List fileData;
      String fileName;
      
      switch (session.format) {
        case ExportFormat.json:
          fileData = await _generateJsonExport(exportData);
          fileName = 'export_${session.id}.json';
          break;
        case ExportFormat.pdf:
          fileData = await _generatePdfExport(exportData);
          fileName = 'export_${session.id}.pdf';
          break;
        case ExportFormat.zip:
          fileData = await _generateZipExport(exportData);
          fileName = 'export_${session.id}.zip';
          break;
        case ExportFormat.encrypted:
          fileData = await _generateEncryptedExport(exportData, session.password);
          fileName = 'export_${session.id}.aes';
          break;
        case ExportFormat.backup:
          fileData = await _generateBackupExport(exportData);
          fileName = 'backup_${session.id}.bak';
          break;
      }

      // 3. Comprimir si es necesario
      if (compressOutput && session.format != ExportFormat.zip) {
        fileData = await _compressData(fileData);
        fileName = fileName.replaceAll(path.extension(fileName), '.gz${path.extension(fileName)}');
      }

      // 4. Aplicar seguridad adicional
      if (session.security == ExportSecurity.passwordProtected) {
        fileData = await _applyPasswordProtection(fileData, session.password!);
        fileName = fileName.replaceAll(path.extension(fileName), '.protected${path.extension(fileName)}');
      }

      // 5. Escribir archivo
      final outputFile = File(path.join(outputPath, fileName));
      await outputFile.writeAsBytes(fileData);

      // 6. Generar hash de verificación
      final fileHash = sha256.convert(fileData).toString();

      // 7. Crear resultado
      final result = ExportResult(
        sessionId: sessionId,
        filePath: outputFile.path,
        fileName: fileName,
        fileSize: fileData.length,
        fileHash: fileHash,
        format: session.format,
        security: session.security,
        recordCount: session.records.length,
        exportedAt: DateTime.now(),
        metadata: {
          'include_metadata': includeMetadata,
          'include_images': includeImages,
          'compressed': compressOutput,
          'records_exported': session.records.length,
          ...session.metadata,
        },
      );

      // 8. Registrar en log de exportación
      await _exportLogDao.createExportLog(
        recordIds: session.records.map((r) => r.id).toList(),
        exportFormat: session.format.toString(),
        filePath: outputFile.path,
        checksum: fileHash,
        metadata: result.metadata,
      );

      session.status = ExportStatus.completed;
      session.result = result;
      
      return result;
      
    } catch (e) {
      session.status = ExportStatus.failed;
      session.error = e.toString();
      throw ExportException('Error ejecutando exportación: $e');
    }
  }

  /// Prepara los datos para exportación
  Future<Map<String, dynamic>> _prepareExportData(
    List<EncryptedRecord> records,
    {
    required bool includeMetadata,
    required bool includeImages,
  }) async {
    final exportData = <String, dynamic>{
      'export_info': {
        'version': '1.0',
        'exported_at': DateTime.now().toIso8601String(),
        'record_count': records.length,
        'include_metadata': includeMetadata,
        'include_images': includeImages,
      },
      'records': <Map<String, dynamic>>[],
    };

    for (final record in records) {
      try {
        // Descifrar datos del registro
        final decryptedData = await _cryptoService.decryptData(
          record.encryptedData,
          'capture_record',
        );

        final recordData = <String, dynamic>{
          'id': record.id,
          'record_type': record.recordType,
          'timestamp': record.timestamp,
          'created_at': DateTime.fromMillisecondsSinceEpoch(record.createdAt).toIso8601String(),
          'updated_at': DateTime.fromMillisecondsSinceEpoch(record.updatedAt).toIso8601String(),
        };

        if (includeMetadata) {
          // Descifrar metadatos si están disponibles
          try {
            final decryptionResult = _cryptoService.decryptAES(
              record.encryptedMetadata,
              record.encryptedAESKey,
              record.metadataIV,
            );
            if (decryptionResult.success) {
              recordData['metadata'] = json.decode(utf8.decode(decryptionResult.decryptedData));
            } else {
              recordData['metadata'] = null;
            }
          } catch (e) {
            recordData['metadata'] = null;
          }
          recordData['session_metadata'] = decryptedData['metadata'];
        }

        // Procesar resultados de captura
        final results = decryptedData['results'] as Map<String, dynamic>? ?? {};
        final processedResults = <String, dynamic>{};

        for (final entry in results.entries) {
          final sideData = entry.value as Map<String, dynamic>;
          final processedSide = <String, dynamic>{
            'timestamp': sideData['timestamp'],
            'quality': sideData['quality'],
            'extracted_data': sideData['extracted_data'],
          };

          if (includeImages) {
            // Convertir imágenes a base64 para exportación
            final originalImage = sideData['original_image'] as Uint8List?;
            final processedImage = sideData['processed_image'] as Uint8List?;
            
            if (originalImage != null) {
              processedSide['original_image'] = base64Encode(originalImage);
            }
            if (processedImage != null) {
              processedSide['processed_image'] = base64Encode(processedImage);
            }
          }

          processedResults[entry.key] = processedSide;
        }

        recordData['capture_results'] = processedResults;
        exportData['records'].add(recordData);
        
      } catch (e) {
        // Registrar error pero continuar con otros registros
        exportData['records'].add({
          'id': record.id,
          'error': 'Error descifrando registro: $e',
          'created_at': DateTime.fromMillisecondsSinceEpoch(record.createdAt).toIso8601String(),
        });
      }
    }

    return exportData;
  }

  /// Genera exportación en formato JSON
  Future<Uint8List> _generateJsonExport(Map<String, dynamic> data) async {
    final jsonString = const JsonEncoder.withIndent('  ').convert(data);
    return Uint8List.fromList(utf8.encode(jsonString));
  }

  /// Genera exportación en formato PDF
  Future<Uint8List> _generatePdfExport(Map<String, dynamic> data) async {
    // Implementación básica - en producción usar pdf package
    final content = StringBuffer();
    content.writeln('ATOM OCR AI - EXPORT REPORT');
    content.writeln('=' * 50);
    content.writeln();
    
    final exportInfo = data['export_info'] as Map<String, dynamic>;
    content.writeln('Export Date: ${exportInfo['exported_at']}');
    content.writeln('Record Count: ${exportInfo['record_count']}');
    content.writeln();
    
    final records = data['records'] as List<dynamic>;
    for (int i = 0; i < records.length; i++) {
      final record = records[i] as Map<String, dynamic>;
      content.writeln('Record ${i + 1}:');
      content.writeln('  ID: ${record['id']}');
      content.writeln('  Type: ${record['document_type']}');
      content.writeln('  Created: ${record['created_at']}');
      content.writeln();
    }
    
    return Uint8List.fromList(utf8.encode(content.toString()));
  }

  /// Genera exportación en formato ZIP
  Future<Uint8List> _generateZipExport(Map<String, dynamic> data) async {
    final archive = Archive();
    
    // Agregar archivo JSON con datos
    final jsonData = await _generateJsonExport(data);
    archive.addFile(ArchiveFile('export_data.json', jsonData.length, jsonData));
    
    // Agregar imágenes individuales si están incluidas
    final records = data['records'] as List<dynamic>;
    for (int i = 0; i < records.length; i++) {
      final record = records[i] as Map<String, dynamic>;
      final results = record['capture_results'] as Map<String, dynamic>? ?? {};
      
      for (final entry in results.entries) {
        final sideData = entry.value as Map<String, dynamic>;
        
        if (sideData.containsKey('original_image')) {
          final imageData = base64Decode(sideData['original_image']);
          archive.addFile(ArchiveFile(
            'images/record_${i + 1}_${entry.key}_original.jpg',
            imageData.length,
            imageData,
          ));
        }
        
        if (sideData.containsKey('processed_image')) {
          final imageData = base64Decode(sideData['processed_image']);
          archive.addFile(ArchiveFile(
            'images/record_${i + 1}_${entry.key}_processed.jpg',
            imageData.length,
            imageData,
          ));
        }
      }
    }
    
    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded ?? <int>[]);
  }

  /// Genera exportación cifrada
  Future<Uint8List> _generateEncryptedExport(
    Map<String, dynamic> data,
    String? password,
  ) async {
    final jsonData = await _generateJsonExport(data);
    
    if (password != null && password.isNotEmpty) {
      // Cifrar con contraseña personalizada
      return await _cryptoService.encryptWithPassword(jsonData, password);
    } else {
      // Cifrar con claves del sistema
      return await _cryptoService.encryptData(data, 'export_data');
    }
  }

  /// Genera exportación de backup
  Future<Uint8List> _generateBackupExport(Map<String, dynamic> data) async {
    // Crear estructura de backup con metadatos adicionales
    final backupData = <String, dynamic>{
      'backup_info': {
        'version': '1.0',
        'created_at': DateTime.now().toIso8601String(),
        'backup_type': 'full',
        'app_version': '1.0.0',
      },
      'data': data,
    };
    
    // Cifrar el backup completo con las claves del sistema
    return await _cryptoService.encryptData(backupData, 'backup_data');
  }

  /// Comprime los datos
  Future<Uint8List> _compressData(Uint8List data) async {
    final encoded = GZipEncoder().encode(data);
    return Uint8List.fromList(encoded ?? <int>[]);
  }

  /// Aplica protección con contraseña
  Future<Uint8List> _applyPasswordProtection(
    Uint8List data,
    String password,
  ) async {
    return await _cryptoService.encryptWithPassword(data, password);
  }

  /// Verifica la integridad de un archivo exportado
  Future<bool> verifyExportIntegrity(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return false;
      
      final fileData = await file.readAsBytes();
      final currentHash = sha256.convert(fileData).toString();
      
      // Buscar en logs de exportación
      final logs = await _exportLogDao.getLogsByFilePath(filePath);
      if (logs.isEmpty) return false;
      
      return logs.first.checksum == currentHash;
    } catch (e) {
      return false;
    }
  }

  /// Obtiene el estado de una sesión
  ExportSession? getSession(String sessionId) {
    return _activeSessions[sessionId];
  }

  /// Cancela una sesión de exportación
  void cancelSession(String sessionId) {
    _activeSessions.remove(sessionId);
  }

  /// Obtiene estadísticas de exportación
  Future<ExportStatistics> getExportStatistics() async {
    return await _exportLogDao.getExportStatistics();
  }

  /// Limpia sesiones expiradas
  void cleanupExpiredSessions({Duration? maxAge}) {
    final cutoff = DateTime.now().subtract(maxAge ?? const Duration(hours: 2));
    _activeSessions.removeWhere((_, session) => session.createdAt.isBefore(cutoff));
  }

  String _generateSessionId() {
    return 'export_${DateTime.now().millisecondsSinceEpoch}_${_activeSessions.length}';
  }

  /// Libera recursos
  Future<void> dispose() async {
    _activeSessions.clear();
    _isInitialized = false;
  }
}

/// Sesión de exportación
class ExportSession {
  final String id;
  final List<EncryptedRecord> records;
  final ExportFormat format;
  final ExportSecurity security;
  final String? password;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;
  
  ExportStatus status = ExportStatus.pending;
  ExportResult? result;
  String? error;

  ExportSession({
    required this.id,
    required this.records,
    required this.format,
    required this.security,
    this.password,
    required this.metadata,
    required this.createdAt,
  });
}

/// Resultado de exportación
class ExportResult {
  final String sessionId;
  final String filePath;
  final String fileName;
  final int fileSize;
  final String fileHash;
  final ExportFormat format;
  final ExportSecurity security;
  final int recordCount;
  final DateTime exportedAt;
  final Map<String, dynamic> metadata;

  ExportResult({
    required this.sessionId,
    required this.filePath,
    required this.fileName,
    required this.fileSize,
    required this.fileHash,
    required this.format,
    required this.security,
    required this.recordCount,
    required this.exportedAt,
    required this.metadata,
  });

  Map<String, dynamic> toMap() {
    return {
      'session_id': sessionId,
      'file_path': filePath,
      'file_name': fileName,
      'file_size': fileSize,
      'file_hash': fileHash,
      'format': format.toString(),
      'security': security.toString(),
      'record_count': recordCount,
      'exported_at': exportedAt.toIso8601String(),
      'metadata': metadata,
    };
  }
}

/// Estados de exportación
enum ExportStatus {
  pending,
  processing,
  completed,
  failed,
}

/// Niveles de seguridad de exportación
enum ExportSecurity {
  none,
  passwordProtected,
  systemEncrypted,
}

/// Excepción de exportación
class ExportException implements Exception {
  final String message;
  final dynamic originalError;
  final StackTrace? stackTrace;

  ExportException(this.message, [this.originalError, this.stackTrace]);

  @override
  String toString() {
    return 'ExportException: $message${originalError != null ? ' ($originalError)' : ''}';
  }
}