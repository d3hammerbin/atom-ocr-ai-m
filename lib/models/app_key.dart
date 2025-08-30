import 'dart:convert';
import 'dart:typed_data';

/// Modelo para claves de aplicación almacenadas de forma segura
class AppKey {
  final String id;
  final String keyType;
  final Uint8List encryptedKey;
  final Uint8List keyIV;
  final int createdAt;
  final int? expiresAt;
  final bool isActive;

  AppKey({
    required this.id,
    required this.keyType,
    required this.encryptedKey,
    required this.keyIV,
    required this.createdAt,
    this.expiresAt,
    this.isActive = true,
  });

  /// Crea una instancia desde un mapa (base de datos)
  factory AppKey.fromMap(Map<String, dynamic> map) {
    return AppKey(
      id: map['id'] as String,
      keyType: map['key_type'] as String,
      encryptedKey: map['encrypted_key'] as Uint8List,
      keyIV: map['key_iv'] as Uint8List,
      createdAt: map['created_at'] as int,
      expiresAt: map['expires_at'] as int?,
      isActive: (map['is_active'] as int) == 1,
    );
  }

  /// Convierte a mapa para almacenamiento en base de datos
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'key_type': keyType,
      'encrypted_key': encryptedKey,
      'key_iv': keyIV,
      'created_at': createdAt,
      'expires_at': expiresAt,
      'is_active': isActive ? 1 : 0,
    };
  }

  /// Crea una copia con campos modificados
  AppKey copyWith({
    String? id,
    String? keyType,
    Uint8List? encryptedKey,
    Uint8List? keyIV,
    int? createdAt,
    int? expiresAt,
    bool? isActive,
  }) {
    return AppKey(
      id: id ?? this.id,
      keyType: keyType ?? this.keyType,
      encryptedKey: encryptedKey ?? this.encryptedKey,
      keyIV: keyIV ?? this.keyIV,
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      isActive: isActive ?? this.isActive,
    );
  }

  /// Convierte a JSON para exportación
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'key_type': keyType,
      'encrypted_key': base64.encode(encryptedKey),
      'key_iv': base64.encode(keyIV),
      'created_at': createdAt,
      'expires_at': expiresAt,
      'is_active': isActive,
    };
  }

  /// Crea una instancia desde JSON
  factory AppKey.fromJson(Map<String, dynamic> json) {
    return AppKey(
      id: json['id'] as String,
      keyType: json['key_type'] as String,
      encryptedKey: base64.decode(json['encrypted_key'] as String),
      keyIV: base64.decode(json['key_iv'] as String),
      createdAt: json['created_at'] as int,
      expiresAt: json['expires_at'] as int?,
      isActive: json['is_active'] as bool,
    );
  }

  /// Obtiene la fecha de creación
  DateTime get createdDate => DateTime.fromMillisecondsSinceEpoch(createdAt);

  /// Obtiene la fecha de expiración
  DateTime? get expirationDate => expiresAt != null
      ? DateTime.fromMillisecondsSinceEpoch(expiresAt!)
      : null;

  /// Verifica si la clave ha expirado
  bool get isExpired {
    if (expiresAt == null) return false;
    return DateTime.now().millisecondsSinceEpoch > expiresAt!;
  }

  /// Verifica si la clave es válida (activa y no expirada)
  bool get isValid => isActive && !isExpired;

  @override
  String toString() {
    return 'AppKey(id: $id, type: $keyType, active: $isActive, expired: $isExpired)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppKey && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

/// Tipos de claves de aplicación
class KeyType {
  static const String masterKey = 'master_key';
  static const String exportKey = 'export_key';
  static const String backupKey = 'backup_key';
  static const String sessionKey = 'session_key';
  static const String tempKey = 'temp_key';

  static const List<String> all = [
    masterKey,
    exportKey,
    backupKey,
    sessionKey,
    tempKey,
  ];

  /// Obtiene el nombre legible del tipo de clave
  static String getDisplayName(String keyType) {
    switch (keyType) {
      case masterKey:
        return 'Clave Maestra';
      case exportKey:
        return 'Clave de Exportación';
      case backupKey:
        return 'Clave de Respaldo';
      case sessionKey:
        return 'Clave de Sesión';
      case tempKey:
        return 'Clave Temporal';
      default:
        return 'Clave Desconocida';
    }
  }

  /// Verifica si el tipo de clave es válido
  static bool isValid(String keyType) {
    return all.contains(keyType);
  }

  /// Obtiene la duración de vida por defecto para cada tipo de clave
  static Duration? getDefaultLifetime(String keyType) {
    switch (keyType) {
      case masterKey:
        return null; // Sin expiración
      case exportKey:
        return const Duration(days: 30);
      case backupKey:
        return const Duration(days: 90);
      case sessionKey:
        return const Duration(hours: 24);
      case tempKey:
        return const Duration(hours: 1);
      default:
        return const Duration(days: 7);
    }
  }
}