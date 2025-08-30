import 'dart:typed_data';
import '../models/app_key.dart';
import '../services/database_service.dart';
import '../services/crypto_service.dart';

/// DAO para operaciones CRUD seguras de claves de aplicación
class AppKeyDao {
  final DatabaseService _databaseService;
  final CryptoService _cryptoService;
  
  AppKeyDao(this._databaseService, this._cryptoService);
  
  /// Crea y almacena una nueva clave de aplicación
  Future<String> createKey({
    required String keyType,
    required Uint8List keyData,
    DateTime? expiresAt,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      // Validar tipo de clave
      if (!KeyType.isValid(keyType)) {
        throw KeyDaoException('Tipo de clave inválido: $keyType');
      }
      
      // Desactivar claves anteriores del mismo tipo si es necesario
      if (_shouldDeactivatePreviousKeys(keyType)) {
        await _deactivateKeysByType(keyType);
      }
      
      // Cifrar la clave usando RSA
      final encryptedKeyData = await _cryptoService.encryptAESKeyWithRSA(keyData);
      if (encryptedKeyData == null) {
        throw const KeyDaoException('Error cifrando clave con RSA');
      }
      
      // Generar IV para la clave
      final keyIv = _cryptoService.generateIV();
      
      // Crear registro de clave
      final now = DateTime.now();
      final expiration = expiresAt ?? _getDefaultExpiration(keyType);
      
      final appKey = AppKey(
        id: _generateKeyId(keyType),
        keyType: keyType,
        encryptedKey: encryptedKeyData,
        keyIV: keyIv,
        createdAt: now.millisecondsSinceEpoch,
        expiresAt: expiration?.millisecondsSinceEpoch,
        isActive: true,
      );
      
      // Guardar en base de datos
      await _databaseService.insertAppKey(appKey);
      return appKey.id;
    } catch (e) {
      throw KeyDaoException('Error creando clave: $e');
    }
  }
  
  /// Obtiene una clave activa por tipo
  Future<DecryptedKey?> getActiveKey(String keyType) async {
    try {
      final appKey = await _databaseService.getAppKey(keyType);
      if (appKey == null) return null;
      
      return await _decryptKey(appKey);
    } catch (e) {
      throw KeyDaoException('Error obteniendo clave activa: $e');
    }
  }
  
  /// Obtiene una clave específica por ID
  Future<DecryptedKey?> getKey(String id) async {
    try {
      // Buscar por ID en todas las claves
      final allKeys = await getAllKeys();
      final appKey = allKeys.where((key) => key.id == id).firstOrNull;
      if (appKey == null) return null;
      
      return await _decryptKey(appKey);
    } catch (e) {
      throw KeyDaoException('Error obteniendo clave: $e');
    }
  }
  
  /// Obtiene todas las claves con filtros
  Future<List<AppKey>> getAllKeys({
    String? keyType,
    bool? isActive,
    bool includeExpired = false,
  }) async {
    try {
      // Simular getAllAppKeys usando consultas individuales por tipo
      List<AppKey> keys = [];
      
      if (keyType != null) {
        final key = await _databaseService.getAppKey(keyType);
        if (key != null) {
          keys.add(key);
        }
      } else {
        // Obtener claves de todos los tipos conocidos
         for (final type in [KeyType.masterKey, KeyType.sessionKey, KeyType.exportKey, KeyType.backupKey, KeyType.tempKey]) {
          final key = await _databaseService.getAppKey(type);
          if (key != null) {
            keys.add(key);
          }
        }
      }
      
      // Aplicar filtros
      if (isActive != null) {
        keys = keys.where((key) => key.isActive == isActive).toList();
      }
      
      if (!includeExpired) {
        final now = DateTime.now().millisecondsSinceEpoch;
        keys = keys.where((key) {
          return key.expiresAt == null || key.expiresAt! > now;
        }).toList();
      }
      
      return keys;
    } catch (e) {
      throw KeyDaoException('Error obteniendo claves: $e');
    }
  }
  
  /// Rota una clave (crea nueva y desactiva la anterior)
  Future<String> rotateKey(String keyType) async {
    try {
      // Generar nueva clave
      final newKeyData = _cryptoService.generateAESKey();
      
      // Crear nueva clave
      final newKeyId = await createKey(
        keyType: keyType,
        keyData: newKeyData,
      );
      
      return newKeyId;
    } catch (e) {
      throw KeyDaoException('Error rotando clave: $e');
    }
  }
  
  /// Desactiva una clave específica
  Future<bool> deactivateKey(String id) async {
    try {
      // Buscar la clave por ID
      final allKeys = await getAllKeys(includeExpired: true);
      final keyToDeactivate = allKeys.where((key) => key.id == id).firstOrNull;
      
      if (keyToDeactivate == null) {
        return false;
      }
      
      // Desactivar usando el tipo de clave
      await _databaseService.deactivateOldAppKeys(keyToDeactivate.keyType);
      return true;
    } catch (e) {
      throw KeyDaoException('Error desactivando clave: $e');
    }
  }
  
  /// Desactiva todas las claves de un tipo
  Future<int> deactivateKeysByType(String keyType) async {
    try {
      return await _deactivateKeysByType(keyType);
    } catch (e) {
      throw KeyDaoException('Error desactivando claves por tipo: $e');
    }
  }
  
  /// Limpia claves expiradas
  Future<int> cleanupExpiredKeys() async {
    try {
      // Obtener todas las claves y contar las expiradas
      final allKeys = await getAllKeys(includeExpired: true);
      final now = DateTime.now();
      
      int expiredCount = 0;
       final nowMillis = now.millisecondsSinceEpoch;
       for (final key in allKeys) {
         if (key.expiresAt != null && key.expiresAt! < nowMillis) {
           await deactivateKey(key.id);
           expiredCount++;
         }
       }
      
      return expiredCount;
    } catch (e) {
      throw KeyDaoException('Error limpiando claves expiradas: $e');
    }
  }
  
  /// Valida la integridad de una clave
  Future<bool> validateKeyIntegrity(String id) async {
    try {
      final appKey = await _databaseService.getAppKey(id);
      if (appKey == null) return false;
      
      // Intentar descifrar para validar integridad
      await _decryptKey(appKey);
      return true;
    } catch (e) {
      return false;
    }
  }
  
  /// Obtiene estadísticas de claves
  Future<KeyStatistics> getKeyStatistics() async {
    try {
      final allKeys = await getAllKeys(includeExpired: true);
      final now = DateTime.now();
      
      final activeKeys = allKeys.where((key) => key.isActive).length;
      final nowMillis = now.millisecondsSinceEpoch;
      final expiredKeys = allKeys.where((key) {
        return key.expiresAt != null && key.expiresAt! < nowMillis;
      }).length;
      
      final keysByType = <String, int>{};
      for (final key in allKeys) {
        keysByType[key.keyType] = (keysByType[key.keyType] ?? 0) + 1;
      }
      
      return KeyStatistics(
        totalKeys: allKeys.length,
        activeKeys: activeKeys,
        expiredKeys: expiredKeys,
        keysByType: keysByType,
      );
    } catch (e) {
      throw KeyDaoException('Error obteniendo estadísticas de claves: $e');
    }
  }
  
  /// Exporta metadatos de claves (sin datos sensibles)
  Future<List<Map<String, dynamic>>> exportKeyMetadata() async {
    try {
      final keys = await getAllKeys();
      
      return keys.map((key) => {
        'id': key.id,
        'keyType': key.keyType,
        'createdAt': DateTime.fromMillisecondsSinceEpoch(key.createdAt).toIso8601String(),
        'expiresAt': key.expiresAt != null 
            ? DateTime.fromMillisecondsSinceEpoch(key.expiresAt!).toIso8601String() 
            : null,
        'isActive': key.isActive,
        'isExpired': key.isExpired,
      }).toList();
    } catch (e) {
      throw KeyDaoException('Error exportando metadatos de claves: $e');
    }
  }
  
  /// Métodos privados
  
  Future<DecryptedKey> _decryptKey(AppKey appKey) async {
    // Descifrar la clave usando RSA
    final decryptedKeyData = await _cryptoService.decryptAESKeyWithRSA(
      appKey.encryptedKey,
    );
    
    if (decryptedKeyData == null) {
      throw const KeyDaoException('Error descifrando clave con RSA');
    }
    
    return DecryptedKey(
      id: appKey.id,
      keyType: appKey.keyType,
      keyData: decryptedKeyData,
      createdAt: DateTime.fromMillisecondsSinceEpoch(appKey.createdAt),
      expiresAt: appKey.expiresAt != null 
          ? DateTime.fromMillisecondsSinceEpoch(appKey.expiresAt!) 
          : null,
      isActive: appKey.isActive,
    );
  }
  
  Future<int> _deactivateKeysByType(String keyType) async {
    try {
      await _databaseService.deactivateOldAppKeys(keyType);
      return 1; // Retornar 1 como indicador de éxito
    } catch (e) {
      return 0;
    }
  }
  
  bool _shouldDeactivatePreviousKeys(String keyType) {
    // Solo algunos tipos de claves requieren desactivar las anteriores
    return keyType == KeyType.masterKey ||
           keyType == KeyType.sessionKey;
  }
  
  DateTime? _getDefaultExpiration(String keyType) {
    final duration = KeyType.getDefaultLifetime(keyType);
    return duration != null ? DateTime.now().add(duration) : null;
  }
  

  
  String _generateKeyId(String keyType) {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final random = _generateRandomString(6);
    return 'key_${keyType}_${timestamp}_$random';
  }
  
  String _generateRandomString(int length) {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final random = _cryptoService.generateAESKey().take(length);
    return String.fromCharCodes(
      random.map((byte) => chars.codeUnitAt(byte % chars.length)),
    );
  }
  
  /// Getters para tipos de claves comunes
   Future<DecryptedKey?> get master async => await getActiveKey(KeyType.masterKey);
   Future<DecryptedKey?> get session async => await getActiveKey(KeyType.sessionKey);
   Future<DecryptedKey?> get export async => await getActiveKey(KeyType.exportKey);
   Future<DecryptedKey?> get backup async => await getActiveKey(KeyType.backupKey);
   Future<DecryptedKey?> get temporary async => await getActiveKey(KeyType.tempKey);
  
  /// Método para generar números aleatorios seguros
  Uint8List generateSecureRandom(int length) {
    return _cryptoService.generateAESKey().sublist(0, length);
  }
  
  /// Método para obtener duración por defecto
  Duration? getDefaultDuration(String keyType) {
    return KeyType.getDefaultLifetime(keyType);
  }
}

/// Clase para representar una clave descifrada
class DecryptedKey {
  final String id;
  final String keyType;
  final Uint8List keyData;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final bool isActive;
  
  const DecryptedKey({
    required this.id,
    required this.keyType,
    required this.keyData,
    required this.createdAt,
    this.expiresAt,
    required this.isActive,
  });
  
  bool get isExpired {
    return expiresAt != null && expiresAt!.isBefore(DateTime.now());
  }
  
  bool get isValid {
    return isActive && !isExpired;
  }
  
  String get keyTypeDisplayName {
    return KeyType.getDisplayName(keyType);
  }
}

/// Clase para estadísticas de claves
class KeyStatistics {
  final int totalKeys;
  final int activeKeys;
  final int expiredKeys;
  final Map<String, int> keysByType;
  
  const KeyStatistics({
    required this.totalKeys,
    required this.activeKeys,
    required this.expiredKeys,
    required this.keysByType,
  });
  
  int get inactiveKeys => totalKeys - activeKeys;
  
  double get activePercentage {
    return totalKeys > 0 ? (activeKeys / totalKeys) * 100 : 0;
  }
  
  Map<String, dynamic> toJson() {
    return {
      'totalKeys': totalKeys,
      'activeKeys': activeKeys,
      'expiredKeys': expiredKeys,
      'inactiveKeys': inactiveKeys,
      'activePercentage': activePercentage,
      'keysByType': keysByType,
    };
  }
}

/// Excepción para errores del DAO de claves
class KeyDaoException implements Exception {
  final String message;
  
  const KeyDaoException(this.message);
  
  @override
  String toString() => 'KeyDaoException: $message';
}