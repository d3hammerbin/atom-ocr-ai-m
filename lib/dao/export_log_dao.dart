import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:crypto/crypto.dart';
import '../models/export_log.dart';
import '../services/database_service.dart';
import '../services/crypto_service.dart';

/// DAO para operaciones CRUD de logs de exportación
class ExportLogDao {
  final DatabaseService _databaseService;
  final CryptoService _cryptoService;
  
  ExportLogDao(this._databaseService, this._cryptoService);
  
  /// Crea un nuevo log de exportación
  Future<String> createExportLog({
    required List<String> recordIds,
    required String exportFormat,
    String? filePath,
    int? fileSize,
    String? checksum,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      // Validar formato de exportación
      if (!ExportFormat.isValid(exportFormat)) {
        throw ExportLogDaoException('Formato de exportación inválido: $exportFormat');
      }
      
      // Validar que existan los IDs de registros
      if (recordIds.isEmpty) {
        throw const ExportLogDaoException('La lista de IDs de registros no puede estar vacía');
      }
      
      // Verificar que el archivo existe si se proporciona una ruta
      if (filePath != null) {
        final file = File(filePath);
        if (!await file.exists()) {
          throw ExportLogDaoException('El archivo de exportación no existe: $filePath');
        }
        
        // Calcular tamaño del archivo si no se proporciona
        fileSize ??= await file.length();
        
        // Calcular checksum si no se proporciona
        checksum ??= await _calculateFileChecksum(file);
      }
      
      // Crear log de exportación
      final now = DateTime.now();
      final exportLog = ExportLog(
        id: _generateExportLogId(),
        exportTimestamp: now.millisecondsSinceEpoch,
        recordIds: recordIds,
        exportFormat: exportFormat,
        filePath: filePath,
        fileSize: fileSize ?? 0,
        checksum: checksum,
        createdAt: now.millisecondsSinceEpoch,
      );
      
      // Guardar en base de datos
      await _databaseService.insertExportLog(exportLog);
      return exportLog.id;
    } catch (e) {
      throw ExportLogDaoException('Error creando log de exportación: $e');
    }
  }
  
  /// Obtiene un log de exportación por ID
  Future<ExportLog?> getExportLog(String id) async {
    try {
      final logs = await _databaseService.getExportLogs();
      try {
        return logs.firstWhere((log) => log.id == id);
      } catch (e) {
        return null;
      }
    } catch (e) {
      throw ExportLogDaoException('Error obteniendo log de exportación: $e');
    }
  }
  
  /// Obtiene todos los logs de exportación con filtros
  Future<List<ExportLog>> getAllExportLogs({
    String? exportFormat,
    DateTime? startDate,
    DateTime? endDate,
    int? limit,
    int? offset,
  }) async {
    try {
      var logs = await _databaseService.getExportLogs();
      
      // Aplicar filtros
      if (exportFormat != null) {
        logs = logs.where((log) => log.exportFormat == exportFormat).toList();
      }
      
      if (startDate != null) {
        final startTimestamp = startDate.millisecondsSinceEpoch;
        logs = logs.where((log) => log.exportTimestamp >= startTimestamp).toList();
      }
      
      if (endDate != null) {
        final endTimestamp = endDate.millisecondsSinceEpoch;
        logs = logs.where((log) => log.exportTimestamp <= endTimestamp).toList();
      }
      
      // Aplicar offset y limit
      if (offset != null && offset > 0) {
        logs = logs.skip(offset).toList();
      }
      
      if (limit != null && limit > 0) {
        logs = logs.take(limit).toList();
      }
      
      return logs;
    } catch (e) {
      throw ExportLogDaoException('Error obteniendo logs de exportación: $e');
    }
  }
  
  /// Obtiene logs de exportación por formato
  Future<List<ExportLog>> getExportLogsByFormat(String format) async {
    try {
      return await getAllExportLogs(exportFormat: format);
    } catch (e) {
      throw ExportLogDaoException('Error obteniendo logs por formato: $e');
    }
  }
  
  /// Obtiene logs de exportación recientes
  Future<List<ExportLog>> getRecentExportLogs({int limit = 10}) async {
    try {
      return await getAllExportLogs(
        limit: limit,
      );
    } catch (e) {
      throw ExportLogDaoException('Error obteniendo logs recientes: $e');
    }
  }
  
  /// Busca logs de exportación por IDs de registros
  Future<List<ExportLog>> findExportLogsByRecordIds(List<String> recordIds) async {
    try {
      final allLogs = await getAllExportLogs();
      
      return allLogs.where((log) {
        return recordIds.any((recordId) => log.recordIds.contains(recordId));
      }).toList();
    } catch (e) {
      throw ExportLogDaoException('Error buscando logs por IDs de registros: $e');
    }
  }

  /// Obtiene logs de exportación por ruta de archivo
  Future<List<ExportLog>> getLogsByFilePath(String filePath) async {
    try {
      final allLogs = await getAllExportLogs();
      
      return allLogs.where((log) => log.filePath == filePath).toList();
    } catch (e) {
      throw ExportLogDaoException('Error obteniendo logs por ruta de archivo: $e');
    }
  }
  
  /// Verifica la integridad de un archivo de exportación
  Future<bool> verifyExportFileIntegrity(String logId) async {
    try {
      final log = await getExportLog(logId);
      if (log == null || log.filePath == null) return false;
      
      final file = File(log.filePath!);
      if (!await file.exists()) return false;
      
      // Verificar tamaño del archivo
      final currentSize = await file.length();
      if (currentSize != log.fileSize) return false;
      
      // Verificar checksum si está disponible
      if (log.checksum != null) {
        final currentChecksum = await _calculateFileChecksum(file);
        return currentChecksum == log.checksum;
      }
      
      return true;
    } catch (e) {
      return false;
    }
  }
  
  /// Obtiene estadísticas de exportación
  Future<ExportStatistics> getExportStatistics({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      final logs = await getAllExportLogs(
        startDate: startDate,
        endDate: endDate,
      );
      
      final totalExports = logs.length;
      final totalFileSize = logs.fold<int>(
        0,
        (sum, log) => sum + (log.fileSize ?? 0),
      );
      
      final exportsByFormat = <String, int>{};
      final exportsByDate = <String, int>{};
      
      for (final log in logs) {
        // Contar por formato
        exportsByFormat[log.exportFormat] = 
            (exportsByFormat[log.exportFormat] ?? 0) + 1;
        
        // Contar por fecha (día)
        final dateKey = log.exportDate.toIso8601String().split('T')[0];
        exportsByDate[dateKey] = (exportsByDate[dateKey] ?? 0) + 1;
      }
      
      return ExportStatistics(
        totalExports: totalExports,
        totalFileSize: totalFileSize,
        exportsByFormat: exportsByFormat,
        exportsByDate: exportsByDate,
        averageFileSize: totalExports > 0 ? totalFileSize / totalExports : 0,
      );
    } catch (e) {
      throw ExportLogDaoException('Error obteniendo estadísticas: $e');
    }
  }
  
  /// Limpia logs de exportación antiguos
  Future<int> cleanupOldExportLogs({int daysToKeep = 30}) async {
    try {
      final cutoffDate = DateTime.now().subtract(Duration(days: daysToKeep));
      final oldLogs = await getAllExportLogs(
        endDate: cutoffDate,
      );
      
      int deletedCount = 0;
      for (final log in oldLogs) {
        // Eliminar archivo físico si existe
        if (log.filePath != null) {
          final file = File(log.filePath!);
          if (await file.exists()) {
            try {
              await file.delete();
            } catch (e) {
              // Log error pero continúa
              debugPrint('Error eliminando archivo ${log.filePath}: $e');
            }
          }
        }
        
        // Eliminar registro de la base de datos
        // Nota: Esto requeriría un método delete en DatabaseService
        // Por ahora solo contamos
        deletedCount++;
      }
      
      return deletedCount;
    } catch (e) {
      throw ExportLogDaoException('Error limpiando logs antiguos: $e');
    }
  }
  
  /// Exporta metadatos de logs (sin rutas de archivos sensibles)
  Future<List<Map<String, dynamic>>> exportLogMetadata({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      final logs = await getAllExportLogs(
        startDate: startDate,
        endDate: endDate,
      );
      
      return logs.map((log) => {
        'id': log.id,
        'exportTimestamp': DateTime.fromMillisecondsSinceEpoch(log.exportTimestamp).toIso8601String(),
        'recordCount': log.recordIds.length,
        'exportFormat': log.exportFormat,
        'fileSize': log.fileSize,
        'hasChecksum': log.checksum != null,
        'createdAt': DateTime.fromMillisecondsSinceEpoch(log.createdAt).toIso8601String(),
      }).toList();
    } catch (e) {
      throw ExportLogDaoException('Error exportando metadatos: $e');
    }
  }
  
  /// Valida la consistencia de los logs de exportación
  Future<ValidationResult> validateExportLogs() async {
    try {
      final logs = await getAllExportLogs();
      final issues = <String>[];
      int validLogs = 0;
      
      for (final log in logs) {
        bool isValid = true;
        
        // Verificar que el archivo existe si se especifica una ruta
        if (log.filePath != null) {
          final file = File(log.filePath!);
          if (!await file.exists()) {
            issues.add('Archivo faltante para log ${log.id}: ${log.filePath}');
            isValid = false;
          } else {
            // Verificar integridad del archivo
            final integrityValid = await verifyExportFileIntegrity(log.id);
            if (!integrityValid) {
              issues.add('Integridad comprometida para log ${log.id}');
              isValid = false;
            }
          }
        }
        
        // Verificar formato válido
        if (!ExportFormat.isValid(log.exportFormat)) {
          issues.add('Formato inválido para log ${log.id}: ${log.exportFormat}');
          isValid = false;
        }
        
        if (isValid) validLogs++;
      }
      
      return ValidationResult(
        totalLogs: logs.length,
        validLogs: validLogs,
        issues: issues,
      );
    } catch (e) {
      throw ExportLogDaoException('Error validando logs: $e');
    }
  }
  
  /// Métodos privados
  
  Future<String> _calculateFileChecksum(File file) async {
    try {
      final bytes = await file.readAsBytes();
      final digest = sha256.convert(bytes);
      return digest.toString();
    } catch (e) {
      throw ExportLogDaoException('Error calculando checksum: $e');
    }
  }
  
  String _generateExportLogId() {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final random = _generateRandomString(6);
    return 'export_${timestamp}_$random';
  }
  
  String _generateRandomString(int length) {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final random = _cryptoService.generateAESKey().take(length);
    return String.fromCharCodes(
      random.map((byte) => chars.codeUnitAt(byte % chars.length)),
    );
  }
}

/// Clase para estadísticas de exportación
class ExportStatistics {
  final int totalExports;
  final int totalFileSize;
  final Map<String, int> exportsByFormat;
  final Map<String, int> exportsByDate;
  final double averageFileSize;
  
  const ExportStatistics({
    required this.totalExports,
    required this.totalFileSize,
    required this.exportsByFormat,
    required this.exportsByDate,
    required this.averageFileSize,
  });
  
  String get formattedTotalSize {
    if (totalFileSize < 1024) return '${totalFileSize}B';
    if (totalFileSize < 1024 * 1024) return '${(totalFileSize / 1024).toStringAsFixed(1)}KB';
    if (totalFileSize < 1024 * 1024 * 1024) return '${(totalFileSize / (1024 * 1024)).toStringAsFixed(1)}MB';
    return '${(totalFileSize / (1024 * 1024 * 1024)).toStringAsFixed(1)}GB';
  }
  
  String get formattedAverageSize {
    final avgSize = averageFileSize.round();
    if (avgSize < 1024) return '${avgSize}B';
    if (avgSize < 1024 * 1024) return '${(avgSize / 1024).toStringAsFixed(1)}KB';
    if (avgSize < 1024 * 1024 * 1024) return '${(avgSize / (1024 * 1024)).toStringAsFixed(1)}MB';
    return '${(avgSize / (1024 * 1024 * 1024)).toStringAsFixed(1)}GB';
  }
  
  Map<String, dynamic> toJson() {
    return {
      'totalExports': totalExports,
      'totalFileSize': totalFileSize,
      'formattedTotalSize': formattedTotalSize,
      'averageFileSize': averageFileSize,
      'formattedAverageSize': formattedAverageSize,
      'exportsByFormat': exportsByFormat,
      'exportsByDate': exportsByDate,
    };
  }
}

/// Clase para resultados de validación
class ValidationResult {
  final int totalLogs;
  final int validLogs;
  final List<String> issues;
  
  const ValidationResult({
    required this.totalLogs,
    required this.validLogs,
    required this.issues,
  });
  
  int get invalidLogs => totalLogs - validLogs;
  
  double get validPercentage {
    return totalLogs > 0 ? (validLogs / totalLogs) * 100 : 0;
  }
  
  bool get hasIssues => issues.isNotEmpty;
  
  Map<String, dynamic> toJson() {
    return {
      'totalLogs': totalLogs,
      'validLogs': validLogs,
      'invalidLogs': invalidLogs,
      'validPercentage': validPercentage,
      'hasIssues': hasIssues,
      'issues': issues,
    };
  }
}

/// Excepción para errores del DAO de logs de exportación
class ExportLogDaoException implements Exception {
  final String message;
  
  const ExportLogDaoException(this.message);
  
  @override
  String toString() => 'ExportLogDaoException: $message';
}