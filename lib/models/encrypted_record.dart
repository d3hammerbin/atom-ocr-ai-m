import 'dart:convert';
import 'dart:typed_data';

/// Modelo para registros cifrados en la base de datos
class EncryptedRecord {
  final String id;
  final int timestamp;
  final String recordType;
  final Uint8List encryptedData;
  final Uint8List dataIV;
  final Uint8List encryptedMetadata;
  final Uint8List metadataIV;
  final Uint8List encryptedAESKey;
  final Uint8List encryptedHMACKey;
  final Uint8List hmac;
  final int createdAt;
  final int updatedAt;

  EncryptedRecord({
    required this.id,
    required this.timestamp,
    required this.recordType,
    required this.encryptedData,
    required this.dataIV,
    required this.encryptedMetadata,
    required this.metadataIV,
    required this.encryptedAESKey,
    required this.encryptedHMACKey,
    required this.hmac,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Crea una instancia desde un mapa (base de datos)
  factory EncryptedRecord.fromMap(Map<String, dynamic> map) {
    return EncryptedRecord(
      id: map['id'] as String,
      timestamp: map['timestamp'] as int,
      recordType: map['record_type'] as String,
      encryptedData: map['encrypted_data'] as Uint8List,
      dataIV: map['data_iv'] as Uint8List,
      encryptedMetadata: map['encrypted_metadata'] as Uint8List,
      metadataIV: map['metadata_iv'] as Uint8List,
      encryptedAESKey: map['encrypted_aes_key'] as Uint8List,
      encryptedHMACKey: map['encrypted_hmac_key'] as Uint8List,
      hmac: map['hmac'] as Uint8List,
      createdAt: map['created_at'] as int,
      updatedAt: map['updated_at'] as int,
    );
  }

  /// Convierte a mapa para almacenamiento en base de datos
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'timestamp': timestamp,
      'record_type': recordType,
      'encrypted_data': encryptedData,
      'data_iv': dataIV,
      'encrypted_metadata': encryptedMetadata,
      'metadata_iv': metadataIV,
      'encrypted_aes_key': encryptedAESKey,
      'encrypted_hmac_key': encryptedHMACKey,
      'hmac': hmac,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  /// Crea una copia con campos modificados
  EncryptedRecord copyWith({
    String? id,
    int? timestamp,
    String? recordType,
    Uint8List? encryptedData,
    Uint8List? dataIV,
    Uint8List? encryptedMetadata,
    Uint8List? metadataIV,
    Uint8List? encryptedAESKey,
    Uint8List? encryptedHMACKey,
    Uint8List? hmac,
    int? createdAt,
    int? updatedAt,
  }) {
    return EncryptedRecord(
      id: id ?? this.id,
      timestamp: timestamp ?? this.timestamp,
      recordType: recordType ?? this.recordType,
      encryptedData: encryptedData ?? this.encryptedData,
      dataIV: dataIV ?? this.dataIV,
      encryptedMetadata: encryptedMetadata ?? this.encryptedMetadata,
      metadataIV: metadataIV ?? this.metadataIV,
      encryptedAESKey: encryptedAESKey ?? this.encryptedAESKey,
      encryptedHMACKey: encryptedHMACKey ?? this.encryptedHMACKey,
      hmac: hmac ?? this.hmac,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Convierte a JSON para exportación
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'timestamp': timestamp,
      'record_type': recordType,
      'encrypted_data': base64.encode(encryptedData),
      'data_iv': base64.encode(dataIV),
      'encrypted_metadata': base64.encode(encryptedMetadata),
      'metadata_iv': base64.encode(metadataIV),
      'encrypted_aes_key': base64.encode(encryptedAESKey),
      'encrypted_hmac_key': base64.encode(encryptedHMACKey),
      'hmac': base64.encode(hmac),
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  /// Crea una instancia desde JSON
  factory EncryptedRecord.fromJson(Map<String, dynamic> json) {
    return EncryptedRecord(
      id: json['id'] as String,
      timestamp: json['timestamp'] as int,
      recordType: json['record_type'] as String,
      encryptedData: base64.decode(json['encrypted_data'] as String),
      dataIV: base64.decode(json['data_iv'] as String),
      encryptedMetadata: base64.decode(json['encrypted_metadata'] as String),
      metadataIV: base64.decode(json['metadata_iv'] as String),
      encryptedAESKey: base64.decode(json['encrypted_aes_key'] as String),
      encryptedHMACKey: base64.decode(json['encrypted_hmac_key'] as String),
      hmac: base64.decode(json['hmac'] as String),
      createdAt: json['created_at'] as int,
      updatedAt: json['updated_at'] as int,
    );
  }

  /// Obtiene la fecha de creación
  DateTime get createdDate => DateTime.fromMillisecondsSinceEpoch(createdAt);

  /// Obtiene la fecha de actualización
  DateTime get updatedDate => DateTime.fromMillisecondsSinceEpoch(updatedAt);

  /// Obtiene la fecha del timestamp del registro
  DateTime get recordDate => DateTime.fromMillisecondsSinceEpoch(timestamp);

  /// Verifica si es un registro de frente de INE
  bool get isFrontRecord => recordType == RecordType.ineFront;

  /// Verifica si es un registro de reverso de INE
  bool get isBackRecord => recordType == RecordType.ineBack;

  /// Obtiene el tamaño total de los datos cifrados
  int get totalDataSize => 
      encryptedData.length + 
      encryptedMetadata.length + 
      encryptedAESKey.length + 
      encryptedHMACKey.length;

  @override
  String toString() {
    return 'EncryptedRecord(id: $id, type: $recordType, timestamp: $timestamp, dataSize: ${totalDataSize}B)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EncryptedRecord && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

/// Tipos de registros soportados
class RecordType {
  static const String ineFront = 'ine_front';
  static const String ineBack = 'ine_back';
  static const String passport = 'passport';
  static const String license = 'license';
  static const String other = 'other';

  static const List<String> all = [
    ineFront,
    ineBack,
    passport,
    license,
    other,
  ];

  /// Obtiene el nombre legible del tipo de registro
  static String getDisplayName(String recordType) {
    switch (recordType) {
      case ineFront:
        return 'INE - Frente';
      case ineBack:
        return 'INE - Reverso';
      case passport:
        return 'Pasaporte';
      case license:
        return 'Licencia';
      case other:
        return 'Otro';
      default:
        return 'Desconocido';
    }
  }

  /// Verifica si el tipo de registro es válido
  static bool isValid(String recordType) {
    return all.contains(recordType);
  }
}