import 'package:local_auth/local_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'dart:typed_data';

class AuthService {
  final LocalAuthentication _localAuth = LocalAuthentication();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
    ),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  static const String _pinHashKey = 'pin_hash';
  static const String _authSetupKey = 'auth_setup_complete';
  static const String _biometricEnabledKey = 'biometric_enabled';

  /// Verifica si el dispositivo soporta autenticación biométrica
  Future<bool> isBiometricAvailable() async {
    try {
      final bool isAvailable = await _localAuth.canCheckBiometrics;
      final bool isDeviceSupported = await _localAuth.isDeviceSupported();
      return isAvailable && isDeviceSupported;
    } catch (e) {
      return false;
    }
  }

  /// Verifica si el dispositivo tiene configurada seguridad (PIN, patrón, contraseña)
  Future<bool> isDeviceSecure() async {
    try {
      // Intentar obtener biométricos disponibles como indicador de seguridad
      final availableBiometrics = await _localAuth.getAvailableBiometrics();
      
      // Si hay biométricos disponibles, el dispositivo tiene seguridad
      if (availableBiometrics.isNotEmpty) {
        return true;
      }
      
      // Verificar si puede hacer autenticación (requiere seguridad del dispositivo)
      final canCheck = await _localAuth.canCheckBiometrics;
      return canCheck;
    } catch (e) {
      // Si hay error, asumir que no hay seguridad configurada
      return false;
    }
  }

  /// Obtiene los tipos de biometría disponibles
  Future<List<BiometricType>> getAvailableBiometrics() async {
    try {
      return await _localAuth.getAvailableBiometrics();
    } catch (e) {
      return [];
    }
  }

  /// Verifica si la autenticación inicial ya fue configurada
  Future<bool> isAuthSetupComplete() async {
    final setup = await _secureStorage.read(key: _authSetupKey);
    return setup == 'true';
  }

  /// Verifica si la autenticación biométrica está habilitada
  Future<bool> isBiometricEnabled() async {
    final enabled = await _secureStorage.read(key: _biometricEnabledKey);
    return enabled == 'true';
  }

  /// Configura el PIN inicial del usuario
  Future<bool> setupPin(String pin) async {
    try {
      final pinHash = _hashPin(pin);
      await _secureStorage.write(key: _pinHashKey, value: pinHash);
      await _secureStorage.write(key: _authSetupKey, value: 'true');
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Habilita o deshabilita la autenticación biométrica
  Future<bool> setBiometricEnabled(bool enabled) async {
    try {
      await _secureStorage.write(
        key: _biometricEnabledKey, 
        value: enabled.toString()
      );
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Autentica al usuario usando biometría
  Future<bool> authenticateWithBiometric() async {
    try {
      final bool isBiometricEnabled = await this.isBiometricEnabled();
      if (!isBiometricEnabled) {
        return false;
      }

      final bool didAuthenticate = await _localAuth.authenticate(
        localizedReason: 'Autentícate para acceder a tus documentos cifrados',
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );

      return didAuthenticate;
    } catch (e) {
      return false;
    }
  }

  /// Autentica al usuario usando PIN
  Future<bool> authenticateWithPin(String pin) async {
    try {
      final storedHash = await _secureStorage.read(key: _pinHashKey);
      if (storedHash == null) {
        return false;
      }

      final inputHash = _hashPin(pin);
      return storedHash == inputHash;
    } catch (e) {
      return false;
    }
  }

  /// Autentica al usuario (intenta biometría primero, luego PIN)
  Future<AuthResult> authenticate({String? pin}) async {
    try {
      // Verificar si la configuración inicial está completa
      final isSetupComplete = await isAuthSetupComplete();
      if (!isSetupComplete) {
        return AuthResult.setupRequired;
      }

      // Intentar autenticación biométrica si está habilitada
      final isBiometricEnabled = await this.isBiometricEnabled();
      if (isBiometricEnabled && pin == null) {
        final biometricResult = await authenticateWithBiometric();
        if (biometricResult) {
          return AuthResult.success;
        }
        // Si falla la biometría, permitir PIN como respaldo
        return AuthResult.biometricFailed;
      }

      // Autenticación con PIN
      if (pin != null) {
        final pinResult = await authenticateWithPin(pin);
        return pinResult ? AuthResult.success : AuthResult.pinFailed;
      }

      return AuthResult.failed;
    } catch (e) {
      return AuthResult.error;
    }
  }

  /// Cambia el PIN del usuario
  Future<bool> changePin(String currentPin, String newPin) async {
    try {
      // Verificar PIN actual
      final isCurrentPinValid = await authenticateWithPin(currentPin);
      if (!isCurrentPinValid) {
        return false;
      }

      // Establecer nuevo PIN
      return await setupPin(newPin);
    } catch (e) {
      return false;
    }
  }

  /// Resetea toda la configuración de autenticación (solo para desarrollo)
  Future<void> resetAuth() async {
    await _secureStorage.delete(key: _pinHashKey);
    await _secureStorage.delete(key: _authSetupKey);
    await _secureStorage.delete(key: _biometricEnabledKey);
  }

  /// Genera un hash seguro del PIN usando HMAC-SHA256
  String _hashPin(String pin) {
    final salt = utf8.encode('atom_ocr_salt_2024'); // En producción, usar salt aleatorio por usuario
    final key = utf8.encode(pin);
    final hmac = Hmac(sha256, salt);
    final digest = hmac.convert(key);
    return digest.toString();
  }
}

/// Resultado de la autenticación
enum AuthResult {
  success,
  failed,
  setupRequired,
  biometricFailed,
  pinFailed,
  error,
}

/// Extensión para obtener mensajes legibles
extension AuthResultExtension on AuthResult {
  String get message {
    switch (this) {
      case AuthResult.success:
        return 'Autenticación exitosa';
      case AuthResult.failed:
        return 'Autenticación fallida';
      case AuthResult.setupRequired:
        return 'Configuración inicial requerida';
      case AuthResult.biometricFailed:
        return 'Autenticación biométrica fallida';
      case AuthResult.pinFailed:
        return 'PIN incorrecto';
      case AuthResult.error:
        return 'Error en la autenticación';
    }
  }

  bool get isSuccess => this == AuthResult.success;
  bool get requiresSetup => this == AuthResult.setupRequired;
  bool get allowsPinFallback => this == AuthResult.biometricFailed;
}

// Clase PBKDF2 simple para el hash del PIN
class Pbkdf2 {
  final Hmac macAlgorithm;
  final int iterations;
  final int bits;

  Pbkdf2({
    required this.macAlgorithm,
    required this.iterations,
    required this.bits,
  });

  Uint8List deriveKeyFromPassword({
    required String password,
    required Uint8List nonce,
  }) {
    final passwordBytes = utf8.encode(password);
    var result = Uint8List(bits ~/ 8);
    var blockIndex = 1;
    var pos = 0;

    while (pos < result.length) {
      final block = _computeBlock(passwordBytes, nonce, blockIndex);
      final blockLength = (result.length - pos) < block.length 
          ? (result.length - pos) 
          : block.length;
      
      result.setRange(pos, pos + blockLength, block);
      pos += blockLength;
      blockIndex++;
    }

    return result;
  }

  Uint8List _computeBlock(List<int> password, Uint8List salt, int blockIndex) {
    final hmac = Hmac(sha256, password);
    final blockIndexBytes = Uint8List(4);
    blockIndexBytes.buffer.asByteData().setUint32(0, blockIndex, Endian.big);
    
    var u = hmac.convert([...salt, ...blockIndexBytes]).bytes;
    var result = Uint8List.fromList(u);

    for (int i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (int j = 0; j < result.length; j++) {
        result[j] ^= u[j];
      }
    }

    return result;
  }
}