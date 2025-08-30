import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';

import '../models/encrypted_record.dart';
import '../models/app_key.dart';
import '../models/export_log.dart';

class DatabaseService {
  Database? _database;
  
  static const String _databaseName = 'atom_ocr_encrypted.db';
  static const int _databaseVersion = 1;
  
  // Nombres de tablas
  static const String _encryptedRecordsTable = 'encrypted_records';
  static const String _appKeysTable = 'app_keys';
  static const String _exportLogsTable = 'export_logs';

  DatabaseService();

  /// Inicializa la base de datos cifrada
  Future<void> initialize() async {
    if (_database != null) return;

    try {
      final documentsDirectory = await getApplicationDocumentsDirectory();
      final path = join(documentsDirectory.path, _databaseName);
      
      // Generar contraseña para SQLCipher usando datos del keystore
      final dbPassword = await _generateDatabasePassword();
      
      _database = await openDatabase(
        path,
        version: _databaseVersion,
        password: dbPassword,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
        onConfigure: _onConfigure,
      );
    } catch (e) {
      throw DatabaseException('Error inicializando base de datos: $e');
    }
  }

  /// Configura la base de datos
  Future<void> _onConfigure(Database db) async {
    try {
      // Habilitar claves foráneas
      await db.execute('PRAGMA foreign_keys = ON');
      
      // Configurar modo journal usando rawQuery para manejar el resultado
      final journalResult = await db.rawQuery('PRAGMA journal_mode = DELETE');
      print('Journal mode configurado: $journalResult');
      
      // Configurar sincronización para seguridad
      final syncResult = await db.rawQuery('PRAGMA synchronous = NORMAL');
      print('Synchronous mode configurado: $syncResult');
      
    } catch (e) {
      print('Error configurando base de datos: $e');
      // Continuar sin configuración avanzada si hay errores
    }
  }

  /// Crea las tablas de la base de datos
  Future<void> _onCreate(Database db, int version) async {
    // Tabla de registros cifrados
    await db.execute('''
      CREATE TABLE $_encryptedRecordsTable (
        id TEXT PRIMARY KEY,
        timestamp INTEGER NOT NULL,
        record_type TEXT NOT NULL,
        encrypted_data BLOB NOT NULL,
        data_iv BLOB NOT NULL,
        encrypted_metadata BLOB NOT NULL,
        metadata_iv BLOB NOT NULL,
        encrypted_aes_key BLOB NOT NULL,
        encrypted_hmac_key BLOB NOT NULL,
        hmac BLOB NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    // Tabla de claves de aplicación
    await db.execute('''
      CREATE TABLE $_appKeysTable (
        id TEXT PRIMARY KEY,
        key_type TEXT NOT NULL,
        encrypted_key BLOB NOT NULL,
        key_iv BLOB NOT NULL,
        created_at INTEGER NOT NULL,
        expires_at INTEGER,
        is_active INTEGER NOT NULL DEFAULT 1
      )
    ''');

    // Tabla de logs de exportación
    await db.execute('''
      CREATE TABLE $_exportLogsTable (
        id TEXT PRIMARY KEY,
        export_timestamp INTEGER NOT NULL,
        record_ids TEXT NOT NULL,
        export_format TEXT NOT NULL,
        file_path TEXT,
        file_size INTEGER,
        checksum TEXT,
        created_at INTEGER NOT NULL
      )
    ''');

    // Índices para optimizar consultas
    await db.execute('CREATE INDEX idx_encrypted_records_timestamp ON $_encryptedRecordsTable(timestamp)');
    await db.execute('CREATE INDEX idx_encrypted_records_type ON $_encryptedRecordsTable(record_type)');
    await db.execute('CREATE INDEX idx_app_keys_type ON $_appKeysTable(key_type)');
    await db.execute('CREATE INDEX idx_export_logs_timestamp ON $_exportLogsTable(export_timestamp)');
  }

  /// Actualiza la base de datos
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Implementar migraciones futuras aquí
  }

  /// Genera contraseña para SQLCipher basada en claves RSA
  Future<String> _generateDatabasePassword() async {
    // En una implementación real, esto debería usar datos únicos del dispositivo
    // y las claves RSA para generar una contraseña determinística pero segura
    return 'AtomOCR_SecureDB_2024_v1';
  }

  /// Inserta un registro cifrado
  Future<String> insertEncryptedRecord(EncryptedRecord record) async {
    final db = await _getDatabase();
    
    await db.insert(
      _encryptedRecordsTable,
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    
    return record.id;
  }

  /// Obtiene un registro cifrado por ID
  Future<EncryptedRecord?> getEncryptedRecord(String id) async {
    final db = await _getDatabase();
    
    final maps = await db.query(
      _encryptedRecordsTable,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    
    if (maps.isEmpty) return null;
    
    return EncryptedRecord.fromMap(maps.first);
  }

  /// Obtiene todos los registros cifrados
  Future<List<EncryptedRecord>> getAllEncryptedRecords() async {
    final db = await _getDatabase();
    
    final maps = await db.query(
      _encryptedRecordsTable,
      orderBy: 'timestamp DESC',
    );
    
    return maps.map((map) => EncryptedRecord.fromMap(map)).toList();
  }

  /// Obtiene registros por tipo
  Future<List<EncryptedRecord>> getRecordsByType(String recordType) async {
    final db = await _getDatabase();
    
    final maps = await db.query(
      _encryptedRecordsTable,
      where: 'record_type = ?',
      whereArgs: [recordType],
      orderBy: 'timestamp DESC',
    );
    
    return maps.map((map) => EncryptedRecord.fromMap(map)).toList();
  }

  /// Obtiene registros en un rango de fechas
  Future<List<EncryptedRecord>> getRecordsByDateRange(
    DateTime startDate,
    DateTime endDate,
  ) async {
    final db = await _getDatabase();
    
    final maps = await db.query(
      _encryptedRecordsTable,
      where: 'timestamp BETWEEN ? AND ?',
      whereArgs: [
        startDate.millisecondsSinceEpoch,
        endDate.millisecondsSinceEpoch,
      ],
      orderBy: 'timestamp DESC',
    );
    
    return maps.map((map) => EncryptedRecord.fromMap(map)).toList();
  }

  /// Actualiza un registro cifrado
  Future<void> updateEncryptedRecord(EncryptedRecord record) async {
    final db = await _getDatabase();
    
    await db.update(
      _encryptedRecordsTable,
      record.toMap(),
      where: 'id = ?',
      whereArgs: [record.id],
    );
  }

  /// Elimina un registro cifrado
  Future<void> deleteEncryptedRecord(String id) async {
    final db = await _getDatabase();
    
    await db.delete(
      _encryptedRecordsTable,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Inserta una clave de aplicación
  Future<void> insertAppKey(AppKey appKey) async {
    final db = await _getDatabase();
    
    await db.insert(
      _appKeysTable,
      appKey.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Obtiene una clave de aplicación por tipo
  Future<AppKey?> getAppKey(String keyType) async {
    final db = await _getDatabase();
    
    final maps = await db.query(
      _appKeysTable,
      where: 'key_type = ? AND is_active = 1',
      whereArgs: [keyType],
      orderBy: 'created_at DESC',
      limit: 1,
    );
    
    if (maps.isEmpty) return null;
    
    return AppKey.fromMap(maps.first);
  }

  /// Desactiva claves de aplicación antiguas
  Future<void> deactivateOldAppKeys(String keyType) async {
    final db = await _getDatabase();
    
    await db.update(
      _appKeysTable,
      {'is_active': 0, 'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'key_type = ?',
      whereArgs: [keyType],
    );
  }

  /// Inserta un log de exportación
  Future<void> insertExportLog(ExportLog exportLog) async {
    final db = await _getDatabase();
    
    await db.insert(
      _exportLogsTable,
      exportLog.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Obtiene logs de exportación
  Future<List<ExportLog>> getExportLogs({int? limit}) async {
    final db = await _getDatabase();
    
    final maps = await db.query(
      _exportLogsTable,
      orderBy: 'export_timestamp DESC',
      limit: limit,
    );
    
    return maps.map((map) => ExportLog.fromMap(map)).toList();
  }

  /// Obtiene estadísticas de la base de datos
  Future<DatabaseStats> getDatabaseStats() async {
    final db = await _getDatabase();
    
    final recordCount = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM $_encryptedRecordsTable')
    ) ?? 0;
    
    final exportCount = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM $_exportLogsTable')
    ) ?? 0;
    
    final oldestRecord = await db.rawQuery(
      'SELECT MIN(timestamp) as oldest FROM $_encryptedRecordsTable'
    );
    
    final newestRecord = await db.rawQuery(
      'SELECT MAX(timestamp) as newest FROM $_encryptedRecordsTable'
    );
    
    return DatabaseStats(
      totalRecords: recordCount,
      totalExports: exportCount,
      oldestRecordTimestamp: oldestRecord.first['oldest'] as int?,
      newestRecordTimestamp: newestRecord.first['newest'] as int?,
    );
  }

  /// Ejecuta limpieza de registros antiguos
  Future<int> cleanupOldRecords(DateTime cutoffDate) async {
    final db = await _getDatabase();
    
    return await db.delete(
      _encryptedRecordsTable,
      where: 'timestamp < ?',
      whereArgs: [cutoffDate.millisecondsSinceEpoch],
    );
  }

  /// Verifica la integridad de la base de datos
  Future<bool> verifyDatabaseIntegrity() async {
    try {
      final db = await _getDatabase();
      final result = await db.rawQuery('PRAGMA integrity_check');
      return result.first['integrity_check'] == 'ok';
    } catch (e) {
      return false;
    }
  }

  /// Obtiene la instancia de base de datos
  Future<Database> _getDatabase() async {
    if (_database == null) {
      await initialize();
    }
    return _database!;
  }

  /// Cierra la base de datos
  Future<void> close() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }

  /// Elimina la base de datos (solo para desarrollo)
  Future<void> deleteDatabase() async {
    await close();
    final documentsDirectory = await getApplicationDocumentsDirectory();
    final path = join(documentsDirectory.path, _databaseName);
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }
}

/// Estadísticas de la base de datos
class DatabaseStats {
  final int totalRecords;
  final int totalExports;
  final int? oldestRecordTimestamp;
  final int? newestRecordTimestamp;

  DatabaseStats({
    required this.totalRecords,
    required this.totalExports,
    this.oldestRecordTimestamp,
    this.newestRecordTimestamp,
  });

  DateTime? get oldestRecordDate => oldestRecordTimestamp != null
      ? DateTime.fromMillisecondsSinceEpoch(oldestRecordTimestamp!)
      : null;

  DateTime? get newestRecordDate => newestRecordTimestamp != null
      ? DateTime.fromMillisecondsSinceEpoch(newestRecordTimestamp!)
      : null;
}

/// Excepción personalizada para errores de base de datos
class DatabaseException implements Exception {
  final String message;
  
  DatabaseException(this.message);
  
  @override
  String toString() => 'DatabaseException: $message';
}