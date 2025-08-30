import 'package:pointycastle/export.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'keystore_service.dart';

class CryptoService {
  final KeystoreService _keystoreService;
  final Random _secureRandom = Random.secure();

  CryptoService(this._keystoreService);

  /// Genera una clave AES-256 aleatoria
  Uint8List generateAESKey() {
    final key = Uint8List(32); // 256 bits
    for (int i = 0; i < key.length; i++) {
      key[i] = _secureRandom.nextInt(256);
    }
    return key;
  }

  /// Genera un IV (Initialization Vector) aleatorio para AES
  Uint8List generateIV() {
    final iv = Uint8List(16); // 128 bits para AES
    for (int i = 0; i < iv.length; i++) {
      iv[i] = _secureRandom.nextInt(256);
    }
    return iv;
  }

  /// Cifra datos usando AES-256-CBC
  EncryptionResult encryptAES(Uint8List data, Uint8List key, {Uint8List? iv}) {
    try {
      final actualIV = iv ?? generateIV();
      
      final cipher = CBCBlockCipher(AESEngine())
        ..init(true, ParametersWithIV(KeyParameter(key), actualIV));

      // Aplicar padding PKCS7
      final paddedData = _applyPKCS7Padding(data, 16);
      final encryptedData = Uint8List(paddedData.length);

      var offset = 0;
      while (offset < paddedData.length) {
        offset += cipher.processBlock(paddedData, offset, encryptedData, offset);
      }

      return EncryptionResult(
        encryptedData: encryptedData,
        iv: actualIV,
        success: true,
      );
    } catch (e) {
      return EncryptionResult(
        encryptedData: Uint8List(0),
        iv: Uint8List(0),
        success: false,
        error: e.toString(),
      );
    }
  }

  /// Descifra datos usando AES-256-CBC
  DecryptionResult decryptAES(Uint8List encryptedData, Uint8List key, Uint8List iv) {
    try {
      final cipher = CBCBlockCipher(AESEngine())
        ..init(false, ParametersWithIV(KeyParameter(key), iv));

      final decryptedData = Uint8List(encryptedData.length);
      var offset = 0;
      while (offset < encryptedData.length) {
        offset += cipher.processBlock(encryptedData, offset, decryptedData, offset);
      }

      // Remover padding PKCS7
      final unpaddedData = _removePKCS7Padding(decryptedData);

      return DecryptionResult(
        decryptedData: unpaddedData,
        success: true,
      );
    } catch (e) {
      return DecryptionResult(
        decryptedData: Uint8List(0),
        success: false,
        error: e.toString(),
      );
    }
  }

  /// Cifra una clave AES usando RSA (para almacenamiento seguro)
  Future<Uint8List?> encryptAESKeyWithRSA(Uint8List aesKey) async {
    return await _keystoreService.encryptWithPublicKey(aesKey);
  }

  /// Descifra una clave AES usando RSA
  Future<Uint8List?> decryptAESKeyWithRSA(Uint8List encryptedAESKey) async {
    return await _keystoreService.decryptWithPrivateKey(encryptedAESKey);
  }

  /// Genera HMAC-SHA256 para verificación de integridad
  Uint8List generateHMAC(Uint8List data, Uint8List key) {
    final hmac = Hmac(sha256, key);
    final digest = hmac.convert(data);
    return Uint8List.fromList(digest.bytes);
  }

  /// Verifica HMAC-SHA256
  bool verifyHMAC(Uint8List data, Uint8List key, Uint8List expectedHMAC) {
    final computedHMAC = generateHMAC(data, key);
    return _constantTimeEquals(computedHMAC, expectedHMAC);
  }

  /// Cifra datos con contraseña usando PBKDF2 y AES-256
  Future<Uint8List> encryptWithPassword(Uint8List data, String password) async {
    try {
      // Generar salt aleatorio
      final salt = Uint8List(32);
      for (int i = 0; i < salt.length; i++) {
        salt[i] = _secureRandom.nextInt(256);
      }

      // Derivar clave usando PBKDF2
      final pbkdf2 = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
        ..init(Pbkdf2Parameters(salt, 10000, 32));
      
      final key = pbkdf2.process(utf8.encode(password));
      
      // Cifrar datos
      final encryptionResult = encryptAES(data, key);
      if (!encryptionResult.success) {
        throw Exception('Error en cifrado AES: ${encryptionResult.error}');
      }

      // Combinar salt + IV + datos cifrados
      final result = Uint8List.fromList([
        ...salt,
        ...encryptionResult.iv,
        ...encryptionResult.encryptedData,
      ]);

      return result;
    } catch (e) {
      throw Exception('Error cifrando con contraseña: $e');
    }
  }

  /// Descifra datos con contraseña usando PBKDF2 y AES-256
  Future<Uint8List> decryptWithPassword(Uint8List encryptedData, String password) async {
    try {
      if (encryptedData.length < 48) { // 32 salt + 16 IV mínimo
        throw Exception('Datos cifrados inválidos');
      }

      // Extraer componentes
      final salt = encryptedData.sublist(0, 32);
      final iv = encryptedData.sublist(32, 48);
      final ciphertext = encryptedData.sublist(48);

      // Derivar clave usando PBKDF2
      final pbkdf2 = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
        ..init(Pbkdf2Parameters(salt, 10000, 32));
      
      final key = pbkdf2.process(utf8.encode(password));
      
      // Descifrar datos
      final decryptionResult = decryptAES(ciphertext, key, iv);
      if (!decryptionResult.success) {
        throw Exception('Error en descifrado AES: ${decryptionResult.error}');
      }

      return decryptionResult.decryptedData;
    } catch (e) {
      throw Exception('Error descifrando con contraseña: $e');
    }
  }

  /// Cifra datos genéricos con identificador
  Future<Uint8List> encryptData(Map<String, dynamic> data, String identifier) async {
    try {
      // Serializar datos a JSON
      final jsonData = json.encode(data);
      final dataBytes = utf8.encode(jsonData);
      
      // Generar clave AES única
      final aesKey = generateAESKey();
      
      // Cifrar datos
      final encryptionResult = encryptAES(dataBytes, aesKey);
      if (!encryptionResult.success) {
        throw Exception('Error en cifrado AES: ${encryptionResult.error}');
      }

      // Cifrar clave AES con RSA
      final encryptedAESKey = await encryptAESKeyWithRSA(aesKey);
      if (encryptedAESKey == null) {
        throw Exception('Error cifrando clave AES con RSA');
      }

      // Generar HMAC para integridad
      final hmacKey = generateAESKey();
      final encryptedHMACKey = await encryptAESKeyWithRSA(hmacKey);
      if (encryptedHMACKey == null) {
        throw Exception('Error cifrando clave HMAC con RSA');
      }

      final hmac = generateHMAC(encryptionResult.encryptedData, hmacKey);

      // Combinar todos los componentes
      final result = Uint8List.fromList([
        ...encryptedAESKey,
        ...encryptedHMACKey,
        ...encryptionResult.iv,
        ...hmac,
        ...encryptionResult.encryptedData,
      ]);

      return result;
    } catch (e) {
      throw Exception('Error cifrando datos: $e');
    }
  }

  /// Descifra datos genéricos con identificador
  Future<Map<String, dynamic>> decryptData(Uint8List encryptedData, String identifier) async {
    try {
      // Verificar longitud mínima
      if (encryptedData.length < 256 + 256 + 16 + 32) { // RSA key + RSA key + IV + HMAC mínimo
        throw Exception('Datos cifrados inválidos');
      }

      // Extraer componentes (asumiendo claves RSA de 256 bytes)
      final encryptedAESKey = encryptedData.sublist(0, 256);
      final encryptedHMACKey = encryptedData.sublist(256, 512);
      final iv = encryptedData.sublist(512, 528);
      final hmac = encryptedData.sublist(528, 560);
      final ciphertext = encryptedData.sublist(560);

      // Descifrar claves
      final aesKey = await decryptAESKeyWithRSA(encryptedAESKey);
      final hmacKey = await decryptAESKeyWithRSA(encryptedHMACKey);
      
      if (aesKey == null || hmacKey == null) {
        throw Exception('Error descifrando claves RSA');
      }

      // Verificar integridad
      if (!verifyHMAC(ciphertext, hmacKey, hmac)) {
        throw Exception('Verificación de integridad HMAC fallida');
      }

      // Descifrar datos
      final decryptionResult = decryptAES(ciphertext, aesKey, iv);
      if (!decryptionResult.success) {
        throw Exception('Error en descifrado AES: ${decryptionResult.error}');
      }

      // Deserializar JSON
      final jsonString = utf8.decode(decryptionResult.decryptedData);
      return json.decode(jsonString) as Map<String, dynamic>;
    } catch (e) {
      throw Exception('Error descifrando datos: $e');
    }
  }

  /// Cifra datos de imagen con metadatos
  Future<ImageEncryptionResult> encryptImageData({
    required Uint8List imageData,
    required Map<String, dynamic> metadata,
  }) async {
    try {
      // Generar clave AES única para esta imagen
      final aesKey = generateAESKey();
      final hmacKey = generateAESKey(); // Clave separada para HMAC

      // Cifrar datos de imagen
      final imageEncryption = encryptAES(imageData, aesKey);
      if (!imageEncryption.success) {
        return ImageEncryptionResult(
          success: false,
          error: 'Error cifrando imagen: ${imageEncryption.error}',
        );
      }

      // Cifrar metadatos
      final metadataJson = json.encode(metadata);
      final metadataBytes = utf8.encode(metadataJson);
      final metadataEncryption = encryptAES(metadataBytes, aesKey);
      if (!metadataEncryption.success) {
        return ImageEncryptionResult(
          success: false,
          error: 'Error cifrando metadatos: ${metadataEncryption.error}',
        );
      }

      // Cifrar claves AES con RSA
      final encryptedAESKey = await encryptAESKeyWithRSA(aesKey);
      final encryptedHMACKey = await encryptAESKeyWithRSA(hmacKey);
      
      if (encryptedAESKey == null || encryptedHMACKey == null) {
        return ImageEncryptionResult(
          success: false,
          error: 'Error cifrando claves con RSA',
        );
      }

      // Generar HMAC de los datos cifrados
      final combinedData = Uint8List.fromList([
        ...imageEncryption.encryptedData,
        ...metadataEncryption.encryptedData,
      ]);
      final hmac = generateHMAC(combinedData, hmacKey);

      return ImageEncryptionResult(
        success: true,
        encryptedImageData: imageEncryption.encryptedData,
        imageIV: imageEncryption.iv,
        encryptedMetadata: metadataEncryption.encryptedData,
        metadataIV: metadataEncryption.iv,
        encryptedAESKey: encryptedAESKey,
        encryptedHMACKey: encryptedHMACKey,
        hmac: hmac,
      );
    } catch (e) {
      return ImageEncryptionResult(
        success: false,
        error: 'Error general en cifrado: $e',
      );
    }
  }

  /// Descifra datos de imagen con verificación de integridad
  Future<ImageDecryptionResult> decryptImageData({
    required Uint8List encryptedImageData,
    required Uint8List imageIV,
    required Uint8List encryptedMetadata,
    required Uint8List metadataIV,
    required Uint8List encryptedAESKey,
    required Uint8List encryptedHMACKey,
    required Uint8List expectedHMAC,
  }) async {
    try {
      // Descifrar claves AES
      final aesKey = await decryptAESKeyWithRSA(encryptedAESKey);
      final hmacKey = await decryptAESKeyWithRSA(encryptedHMACKey);
      
      if (aesKey == null || hmacKey == null) {
        return ImageDecryptionResult(
          success: false,
          error: 'Error descifrando claves RSA',
        );
      }

      // Verificar integridad con HMAC
      final combinedData = Uint8List.fromList([
        ...encryptedImageData,
        ...encryptedMetadata,
      ]);
      
      if (!verifyHMAC(combinedData, hmacKey, expectedHMAC)) {
        return ImageDecryptionResult(
          success: false,
          error: 'Verificación de integridad HMAC fallida',
        );
      }

      // Descifrar imagen
      final imageDecryption = decryptAES(encryptedImageData, aesKey, imageIV);
      if (!imageDecryption.success) {
        return ImageDecryptionResult(
          success: false,
          error: 'Error descifrando imagen: ${imageDecryption.error}',
        );
      }

      // Descifrar metadatos
      final metadataDecryption = decryptAES(encryptedMetadata, aesKey, metadataIV);
      if (!metadataDecryption.success) {
        return ImageDecryptionResult(
          success: false,
          error: 'Error descifrando metadatos: ${metadataDecryption.error}',
        );
      }

      // Parsear metadatos JSON
      final metadataJson = utf8.decode(metadataDecryption.decryptedData);
      final metadata = json.decode(metadataJson) as Map<String, dynamic>;

      return ImageDecryptionResult(
        success: true,
        imageData: imageDecryption.decryptedData,
        metadata: metadata,
      );
    } catch (e) {
      return ImageDecryptionResult(
        success: false,
        error: 'Error general en descifrado: $e',
      );
    }
  }

  /// Aplica padding PKCS7
  Uint8List _applyPKCS7Padding(Uint8List data, int blockSize) {
    final paddingLength = blockSize - (data.length % blockSize);
    final paddedData = Uint8List(data.length + paddingLength);
    paddedData.setRange(0, data.length, data);
    
    for (int i = data.length; i < paddedData.length; i++) {
      paddedData[i] = paddingLength;
    }
    
    return paddedData;
  }

  /// Remueve padding PKCS7
  Uint8List _removePKCS7Padding(Uint8List paddedData) {
    final paddingLength = paddedData.last;
    return paddedData.sublist(0, paddedData.length - paddingLength);
  }

  /// Comparación en tiempo constante para prevenir ataques de timing
  bool _constantTimeEquals(Uint8List a, Uint8List b) {
    if (a.length != b.length) {
      return false;
    }
    
    int result = 0;
    for (int i = 0; i < a.length; i++) {
      result |= a[i] ^ b[i];
    }
    
    return result == 0;
  }

  /// Limpia datos sensibles de la memoria (best effort)
  void clearSensitiveData(Uint8List data) {
    for (int i = 0; i < data.length; i++) {
      data[i] = 0;
    }
  }
}

/// Resultado de cifrado AES
class EncryptionResult {
  final Uint8List encryptedData;
  final Uint8List iv;
  final bool success;
  final String? error;

  EncryptionResult({
    required this.encryptedData,
    required this.iv,
    required this.success,
    this.error,
  });
}

/// Resultado de descifrado AES
class DecryptionResult {
  final Uint8List decryptedData;
  final bool success;
  final String? error;

  DecryptionResult({
    required this.decryptedData,
    required this.success,
    this.error,
  });
}

/// Resultado de cifrado de imagen
class ImageEncryptionResult {
  final bool success;
  final String? error;
  final Uint8List? encryptedImageData;
  final Uint8List? imageIV;
  final Uint8List? encryptedMetadata;
  final Uint8List? metadataIV;
  final Uint8List? encryptedAESKey;
  final Uint8List? encryptedHMACKey;
  final Uint8List? hmac;

  ImageEncryptionResult({
    required this.success,
    this.error,
    this.encryptedImageData,
    this.imageIV,
    this.encryptedMetadata,
    this.metadataIV,
    this.encryptedAESKey,
    this.encryptedHMACKey,
    this.hmac,
  });
}

/// Resultado de descifrado de imagen
class ImageDecryptionResult {
  final bool success;
  final String? error;
  final Uint8List? imageData;
  final Map<String, dynamic>? metadata;

  ImageDecryptionResult({
    required this.success,
    this.error,
    this.imageData,
    this.metadata,
  });
}