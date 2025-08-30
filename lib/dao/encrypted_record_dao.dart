import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/encrypted_record.dart';
import '../services/database_service.dart';
import '../services/crypto_service.dart';

/// DAO para operaciones CRUD seguras de registros cifrados
class EncryptedRecordDao {
  final DatabaseService _databaseService;
  final CryptoService _cryptoService;
  
  EncryptedRecordDao(this._databaseService, this._cryptoService);
  
  /// Crea y guarda un nuevo registro cifrado
  Future<String> createRecord({
    required String recordType,
    required Map<String, dynamic> data,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      // Serializar datos a JSON
      final dataJson = _serializeData(data);
      
      // Cifrar datos usando el método de cifrado de imagen
      final encryptionResult = await _cryptoService.encryptImageData(
        imageData: Uint8List.fromList(dataJson.codeUnits),
        metadata: metadata ?? {},
      );
      
      if (!encryptionResult.success) {
        throw RecordDaoException('Error cifrando datos: ${encryptionResult.error}');
      }
      
      // Crear registro
      final now = DateTime.now();
      final record = EncryptedRecord(
        id: _generateRecordId(),
        timestamp: now.millisecondsSinceEpoch,
        recordType: recordType,
        encryptedData: encryptionResult.encryptedImageData!,
        dataIV: encryptionResult.imageIV!,
        encryptedMetadata: encryptionResult.encryptedMetadata!,
        metadataIV: encryptionResult.metadataIV!,
        encryptedAESKey: encryptionResult.encryptedAESKey!,
        encryptedHMACKey: encryptionResult.encryptedHMACKey!,
        hmac: encryptionResult.hmac!,
        createdAt: now.millisecondsSinceEpoch,
        updatedAt: now.millisecondsSinceEpoch,
      );
      
      // Guardar en base de datos
      return await _databaseService.insertEncryptedRecord(record);
    } catch (e) {
      throw RecordDaoException('Error creando registro: $e');
    }
  }
  
  /// Obtiene y descifra un registro por ID
  Future<DecryptedRecord?> getRecord(String id) async {
    try {
      final record = await _databaseService.getEncryptedRecord(id);
      if (record == null) return null;
      
      return await _decryptRecord(record);
    } catch (e) {
      throw RecordDaoException('Error obteniendo registro: $e');
    }
  }
  
  /// Obtiene múltiples registros con filtros
  Future<List<DecryptedRecord>> getRecords({
    String? recordType,
    DateTime? startDate,
    DateTime? endDate,
    int? limit,
    int? offset,
  }) async {
    try {
      List<EncryptedRecord> encryptedRecords;
      
      if (recordType != null) {
        encryptedRecords = await _databaseService.getRecordsByType(recordType);
      } else if (startDate != null && endDate != null) {
        encryptedRecords = await _databaseService.getRecordsByDateRange(startDate, endDate);
      } else {
        encryptedRecords = await _databaseService.getAllEncryptedRecords();
      }
      
      // Aplicar limit y offset manualmente si es necesario
      if (offset != null && offset > 0) {
        encryptedRecords = encryptedRecords.skip(offset).toList();
      }
      if (limit != null && limit > 0) {
        encryptedRecords = encryptedRecords.take(limit).toList();
      }
      
      final decryptedRecords = <DecryptedRecord>[];
      
      for (final record in encryptedRecords) {
        try {
          final decrypted = await _decryptRecord(record);
          decryptedRecords.add(decrypted);
        } catch (e) {
          // Log error pero continúa con otros registros
          debugPrint('Error descifrando registro ${record.id}: $e');
        }
      }
      
      return decryptedRecords;
    } catch (e) {
      throw RecordDaoException('Error obteniendo registros: $e');
    }
  }
  
  /// Actualiza un registro existente
  Future<bool> updateRecord(
    String id, {
    Map<String, dynamic>? data,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      final existingRecord = await _databaseService.getEncryptedRecord(id);
      if (existingRecord == null) return false;
      
      // Si no hay cambios, no hacer nada
      if (data == null && metadata == null) return true;
      
      // Descifrar datos existentes si no se proporcionan nuevos
      Map<String, dynamic> finalData = data ?? {};
      Map<String, dynamic>? finalMetadata = metadata;
      
      if (data == null) {
        final decrypted = await _decryptRecord(existingRecord);
        finalData = decrypted.data;
      }
      
      if (metadata == null) {
        final decrypted = await _decryptRecord(existingRecord);
        finalMetadata = decrypted.metadata;
      }
      
      // Cifrar nuevos datos
      final encryptionResult = await _cryptoService.encryptImageData(
        imageData: Uint8List.fromList(_serializeData(finalData).codeUnits),
        metadata: finalMetadata ?? {},
      );
      
      if (!encryptionResult.success) {
        throw RecordDaoException('Error cifrando datos actualizados: ${encryptionResult.error}');
      }
      
      // Crear registro actualizado
      final now = DateTime.now();
      final updatedRecord = existingRecord.copyWith(
        encryptedData: encryptionResult.encryptedImageData!,
        dataIV: encryptionResult.imageIV!,
        encryptedMetadata: encryptionResult.encryptedMetadata!,
        metadataIV: encryptionResult.metadataIV!,
        encryptedAESKey: encryptionResult.encryptedAESKey!,
        encryptedHMACKey: encryptionResult.encryptedHMACKey!,
        hmac: encryptionResult.hmac!,
        updatedAt: now.millisecondsSinceEpoch,
      );
      
      await _databaseService.updateEncryptedRecord(updatedRecord);
      return true;
    } catch (e) {
      throw RecordDaoException('Error actualizando registro: $e');
    }
  }
  
  /// Elimina un registro
  Future<bool> deleteRecord(String id) async {
    try {
      await _databaseService.deleteEncryptedRecord(id);
      return true;
    } catch (e) {
      throw RecordDaoException('Error eliminando registro: $e');
    }
  }
  
  /// Busca registros por contenido (requiere descifrado)
  Future<List<DecryptedRecord>> searchRecords(
    String query, {
    String? recordType,
    int? limit,
  }) async {
    try {
      // Obtener todos los registros del tipo especificado
      final records = await getRecords(
        recordType: recordType,
        limit: limit ?? 100,
      );
      
      // Filtrar por contenido
      final queryLower = query.toLowerCase();
      return records.where((record) {
        final dataString = record.data.toString().toLowerCase();
        final metadataString = record.metadata?.toString().toLowerCase() ?? '';
        return dataString.contains(queryLower) || metadataString.contains(queryLower);
      }).toList();
    } catch (e) {
      throw RecordDaoException('Error buscando registros: $e');
    }
  }
  
  /// Obtiene estadísticas de registros
  Future<RecordStatistics> getStatistics() async {
    try {
      final recordsByType = <String, int>{};
      
      // Obtener todos los registros y contar por tipo
      final allRecords = await _databaseService.getAllEncryptedRecords();
      
      for (final record in allRecords) {
        recordsByType[record.recordType] = (recordsByType[record.recordType] ?? 0) + 1;
      }
      
      // Calcular tamaño aproximado de la base de datos
      int databaseSize = 0;
      for (final record in allRecords) {
        databaseSize += record.encryptedData.length + record.encryptedMetadata.length;
      }
      
      return RecordStatistics(
        totalRecords: allRecords.length,
        recordsByType: recordsByType,
        databaseSize: databaseSize,
      );
    } catch (e) {
      throw RecordDaoException('Error obteniendo estadísticas: $e');
    }
  }
  
  /// Exporta registros a formato JSON
  Future<List<Map<String, dynamic>>> exportRecords({
    List<String>? recordIds,
    String? recordType,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      List<DecryptedRecord> records;
      
      if (recordIds != null) {
        records = [];
        for (final id in recordIds) {
          final record = await getRecord(id);
          if (record != null) {
            records.add(record);
          }
        }
      } else {
        records = await getRecords(
          recordType: recordType,
          startDate: startDate,
          endDate: endDate,
        );
      }
      
      return records.map((record) => record.toJson()).toList();
    } catch (e) {
      throw RecordDaoException('Error exportando registros: $e');
    }
  }
  
  /// Valida la integridad de un registro
  Future<bool> validateRecordIntegrity(String id) async {
    try {
      final record = await _databaseService.getEncryptedRecord(id);
      if (record == null) return false;
      
      // Intentar descifrar para validar integridad
      await _decryptRecord(record);
      return true;
    } catch (e) {
      return false;
    }
  }
  
  /// Métodos privados
  
  Future<DecryptedRecord> _decryptRecord(EncryptedRecord record) async {
    // Descifrar datos usando el método de descifrado de imagen
    final decryptionResult = await _cryptoService.decryptImageData(
      encryptedImageData: record.encryptedData,
      imageIV: record.dataIV,
      encryptedMetadata: record.encryptedMetadata,
      metadataIV: record.metadataIV,
      encryptedAESKey: record.encryptedAESKey,
      encryptedHMACKey: record.encryptedHMACKey,
      expectedHMAC: record.hmac,
    );
    
    if (!decryptionResult.success) {
      throw RecordDaoException('Error descifrando registro: ${decryptionResult.error}');
    }
    
    // Convertir datos descifrados de vuelta a JSON
    final dataJson = String.fromCharCodes(decryptionResult.imageData!);
    final data = _deserializeData(dataJson);
    
    return DecryptedRecord(
      id: record.id,
      timestamp: DateTime.fromMillisecondsSinceEpoch(record.timestamp),
      recordType: record.recordType,
      data: data,
      metadata: decryptionResult.metadata,
      fileSize: record.encryptedData.length + record.encryptedMetadata.length,
    );
  }
  
  String _serializeData(Map<String, dynamic> data) {
    return jsonEncode(data);
  }
  
  Map<String, dynamic> _deserializeData(String json) {
    return jsonDecode(json) as Map<String, dynamic>;
  }
  
  String _generateRecordId() {
    return 'rec_${DateTime.now().millisecondsSinceEpoch}_${_generateRandomString(8)}';
  }
  
  String _generateRandomString(int length) {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final random = _cryptoService.generateAESKey().take(length);
    return String.fromCharCodes(
      random.map((byte) => chars.codeUnitAt(byte % chars.length)),
    );
  }
}

/// Clase para representar un registro descifrado
class DecryptedRecord {
  final String id;
  final DateTime timestamp;
  final String recordType;
  final Map<String, dynamic> data;
  final Map<String, dynamic>? metadata;
  final int fileSize;
  
  const DecryptedRecord({
    required this.id,
    required this.timestamp,
    required this.recordType,
    required this.data,
    this.metadata,
    this.fileSize = 0,
  });
  
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'timestamp': timestamp.toIso8601String(),
      'recordType': recordType,
      'data': data,
      'metadata': metadata,
      'fileSize': fileSize,
    };
  }
}

/// Clase para estadísticas de registros
class RecordStatistics {
  final int totalRecords;
  final Map<String, int> recordsByType;
  final int databaseSize;
  
  const RecordStatistics({
    required this.totalRecords,
    required this.recordsByType,
    required this.databaseSize,
  });
  
  String get formattedDatabaseSize {
    if (databaseSize < 1024) return '${databaseSize}B';
    if (databaseSize < 1024 * 1024) return '${(databaseSize / 1024).toStringAsFixed(1)}KB';
    if (databaseSize < 1024 * 1024 * 1024) return '${(databaseSize / (1024 * 1024)).toStringAsFixed(1)}MB';
    return '${(databaseSize / (1024 * 1024 * 1024)).toStringAsFixed(1)}GB';
  }
}

/// Excepción para errores del DAO
class RecordDaoException implements Exception {
  final String message;
  
  const RecordDaoException(this.message);
  
  @override
  String toString() => 'RecordDaoException: $message';
}