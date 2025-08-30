import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pointycastle/export.dart';
import 'package:asn1lib/asn1lib.dart';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

class KeystoreService {
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
    ),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  static const String _privateKeyKey = 'rsa_private_key';
  static const String _publicKeyKey = 'rsa_public_key';
  static const String _keyGeneratedKey = 'keys_generated';

  /// Verifica si las claves RSA ya fueron generadas
  Future<bool> areKeysGenerated() async {
    final generated = await _secureStorage.read(key: _keyGeneratedKey);
    return generated == 'true';
  }

  /// Genera un nuevo par de claves RSA-2048
  Future<bool> generateRSAKeyPair() async {
    try {
      final keyGen = RSAKeyGenerator();
      final secureRandom = FortunaRandom();
      
      // Inicializar el generador de números aleatorios
      final seedSource = Random.secure();
      final seeds = <int>[];
      for (int i = 0; i < 32; i++) {
        seeds.add(seedSource.nextInt(255));
      }
      secureRandom.seed(KeyParameter(Uint8List.fromList(seeds)));

      // Configurar parámetros para RSA-2048
      final params = RSAKeyGeneratorParameters(
        BigInt.parse('65537'), // Exponente público estándar
        2048, // Tamaño de clave en bits
        64, // Certeza para pruebas de primalidad
      );

      keyGen.init(ParametersWithRandom(params, secureRandom));
      final keyPair = keyGen.generateKeyPair();

      final privateKey = keyPair.privateKey as RSAPrivateKey;
      final publicKey = keyPair.publicKey as RSAPublicKey;

      // Serializar claves en formato PEM
      final privateKeyPem = _encodePrivateKeyToPem(privateKey);
      final publicKeyPem = _encodePublicKeyToPem(publicKey);

      // Almacenar claves de forma segura
      await _secureStorage.write(key: _privateKeyKey, value: privateKeyPem);
      await _secureStorage.write(key: _publicKeyKey, value: publicKeyPem);
      await _secureStorage.write(key: _keyGeneratedKey, value: 'true');

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Obtiene la clave privada RSA
  Future<RSAPrivateKey?> getPrivateKey() async {
    try {
      final privateKeyPem = await _secureStorage.read(key: _privateKeyKey);
      if (privateKeyPem == null) {
        return null;
      }
      return _decodePrivateKeyFromPem(privateKeyPem);
    } catch (e) {
      return null;
    }
  }

  /// Obtiene la clave pública RSA
  Future<RSAPublicKey?> getPublicKey() async {
    try {
      final publicKeyPem = await _secureStorage.read(key: _publicKeyKey);
      if (publicKeyPem == null) {
        return null;
      }
      return _decodePublicKeyFromPem(publicKeyPem);
    } catch (e) {
      return null;
    }
  }

  /// Cifra datos usando la clave pública RSA
  Future<Uint8List?> encryptWithPublicKey(Uint8List data) async {
    try {
      final publicKey = await getPublicKey();
      if (publicKey == null) {
        return null;
      }

      final encryptor = OAEPEncoding(RSAEngine())
        ..init(true, PublicKeyParameter<RSAPublicKey>(publicKey));

      return encryptor.process(data);
    } catch (e) {
      return null;
    }
  }

  /// Descifra datos usando la clave privada RSA
  Future<Uint8List?> decryptWithPrivateKey(Uint8List encryptedData) async {
    try {
      final privateKey = await getPrivateKey();
      if (privateKey == null) {
        return null;
      }

      final decryptor = OAEPEncoding(RSAEngine())
        ..init(false, PrivateKeyParameter<RSAPrivateKey>(privateKey));

      return decryptor.process(encryptedData);
    } catch (e) {
      return null;
    }
  }

  /// Firma datos usando la clave privada RSA
  Future<Uint8List?> signData(Uint8List data) async {
    try {
      final privateKey = await getPrivateKey();
      if (privateKey == null) {
        return null;
      }

      final signer = RSASigner(SHA256Digest(), '0609608648016503040201')
        ..init(true, PrivateKeyParameter<RSAPrivateKey>(privateKey));

      final signature = signer.generateSignature(data);
      return signature.bytes;
    } catch (e) {
      return null;
    }
  }

  /// Verifica la firma de datos usando la clave pública RSA
  Future<bool> verifySignature(Uint8List data, Uint8List signature) async {
    try {
      final publicKey = await getPublicKey();
      if (publicKey == null) {
        return false;
      }

      final verifier = RSASigner(SHA256Digest(), '0609608648016503040201')
        ..init(false, PublicKeyParameter<RSAPublicKey>(publicKey));

      return verifier.verifySignature(data, RSASignature(signature));
    } catch (e) {
      return false;
    }
  }

  /// Elimina todas las claves almacenadas (solo para desarrollo)
  Future<void> deleteKeys() async {
    await _secureStorage.delete(key: _privateKeyKey);
    await _secureStorage.delete(key: _publicKeyKey);
    await _secureStorage.delete(key: _keyGeneratedKey);
  }

  /// Codifica clave privada RSA en formato PEM
  String _encodePrivateKeyToPem(RSAPrivateKey privateKey) {
    final topLevel = ASN1Sequence();
    
    topLevel.add(ASN1Integer(BigInt.from(0))); // version
    topLevel.add(ASN1Integer(privateKey.modulus!));
    topLevel.add(ASN1Integer(privateKey.publicExponent!));
    topLevel.add(ASN1Integer(privateKey.privateExponent!));
    topLevel.add(ASN1Integer(privateKey.p!));
    topLevel.add(ASN1Integer(privateKey.q!));
    topLevel.add(ASN1Integer(privateKey.privateExponent! % (privateKey.p! - BigInt.one)));
    topLevel.add(ASN1Integer(privateKey.privateExponent! % (privateKey.q! - BigInt.one)));
    topLevel.add(ASN1Integer(privateKey.q!.modInverse(privateKey.p!)));

    final dataBase64 = base64.encode(topLevel.encodedBytes);
    return '-----BEGIN RSA PRIVATE KEY-----\n$dataBase64\n-----END RSA PRIVATE KEY-----';
  }

  /// Codifica clave pública RSA en formato PEM
  String _encodePublicKeyToPem(RSAPublicKey publicKey) {
    final topLevel = ASN1Sequence();
    topLevel.add(ASN1Integer(publicKey.modulus!));
    topLevel.add(ASN1Integer(publicKey.publicExponent!));

    final dataBase64 = base64.encode(topLevel.encodedBytes);
    return '-----BEGIN RSA PUBLIC KEY-----\n$dataBase64\n-----END RSA PUBLIC KEY-----';
  }

  /// Decodifica clave privada RSA desde formato PEM
  RSAPrivateKey _decodePrivateKeyFromPem(String pem) {
    final keyData = pem
        .replaceAll('-----BEGIN RSA PRIVATE KEY-----', '')
        .replaceAll('-----END RSA PRIVATE KEY-----', '')
        .replaceAll('\n', '')
        .trim();

    final bytes = base64.decode(keyData);
    final asn1Parser = ASN1Parser(bytes);
    final topLevelSeq = asn1Parser.nextObject() as ASN1Sequence;

    final modulus = (topLevelSeq.elements[1] as ASN1Integer).valueAsBigInteger;
    // final publicExponent = (topLevelSeq.elements![2] as ASN1Integer).valueAsBigInteger; // No utilizado
    final privateExponent = (topLevelSeq.elements[3] as ASN1Integer).valueAsBigInteger;
    final p = (topLevelSeq.elements[4] as ASN1Integer).valueAsBigInteger;
    final q = (topLevelSeq.elements[5] as ASN1Integer).valueAsBigInteger;

    return RSAPrivateKey(
      modulus,
      privateExponent,
      p,
      q,
    );
  }

  /// Decodifica clave pública RSA desde formato PEM
  RSAPublicKey _decodePublicKeyFromPem(String pem) {
    final keyData = pem
        .replaceAll('-----BEGIN RSA PUBLIC KEY-----', '')
        .replaceAll('-----END RSA PUBLIC KEY-----', '')
        .replaceAll('\n', '')
        .trim();

    final bytes = base64.decode(keyData);
    final asn1Parser = ASN1Parser(bytes);
    final topLevelSeq = asn1Parser.nextObject() as ASN1Sequence;

    final modulus = (topLevelSeq.elements[0] as ASN1Integer).valueAsBigInteger;
    final publicExponent = (topLevelSeq.elements[1] as ASN1Integer).valueAsBigInteger;

    return RSAPublicKey(modulus, publicExponent);
  }
}