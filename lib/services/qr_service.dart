import 'dart:io';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

/// Servicio para detección y decodificación de códigos QR
class QRService {
  static const MethodChannel _channel = MethodChannel('atom_ocr_ai/qr');
  
  bool _isInitialized = false;

  /// Inicializar el servicio QR
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      // Inicializar detector QR nativo si está disponible
      await _initializeNativeDetector();
      _isInitialized = true;
    } catch (e) {
      // Continuar con implementación básica si falla la nativa
      _isInitialized = true;
    }
  }

  /// Verificar si el servicio está inicializado
  bool get isInitialized => _isInitialized;

  /// Detectar códigos QR en una imagen
  Future<List<QRResult>> detectQRCodes(
    String imagePath, {
    QRDetectionMode mode = QRDetectionMode.balanced,
    bool tryHarder = false,
  }) async {
    if (!_isInitialized) {
      await initialize();
    }

    try {
      // Intentar detección nativa primero
      final nativeResults = await _detectWithNative(
        imagePath,
        mode,
        tryHarder,
      );
      
      if (nativeResults.isNotEmpty) {
        return nativeResults;
      }
      
      // Fallback a detección básica
      return await _detectWithBasic(imagePath, mode);
    } catch (e) {
      throw QRException('DETECTION_ERROR', 'Error al detectar códigos QR: $e');
    }
  }

  /// Detectar un solo código QR (el más prominente)
  Future<QRResult?> detectSingleQR(
    String imagePath, {
    QRDetectionMode mode = QRDetectionMode.balanced,
  }) async {
    final results = await detectQRCodes(imagePath, mode: mode);
    
    if (results.isEmpty) return null;
    
    // Retornar el QR con mayor confianza o área
    results.sort((a, b) {
      final aScore = a.confidence * a.boundingBox.area;
      final bScore = b.confidence * b.boundingBox.area;
      return bScore.compareTo(aScore);
    });
    
    return results.first;
  }

  /// Validar si una imagen contiene códigos QR
  Future<bool> hasQRCodes(String imagePath) async {
    try {
      final results = await detectQRCodes(
        imagePath,
        mode: QRDetectionMode.fast,
      );
      return results.isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  /// Decodificar datos específicos de QR según el tipo
  QRData decodeQRData(String rawData, QRType type) {
    try {
      switch (type) {
        case QRType.url:
          return _decodeURL(rawData);
        case QRType.wifi:
          return _decodeWiFi(rawData);
        case QRType.contact:
          return _decodeContact(rawData);
        case QRType.sms:
          return _decodeSMS(rawData);
        case QRType.email:
          return _decodeEmail(rawData);
        case QRType.phone:
          return _decodePhone(rawData);
        case QRType.location:
          return _decodeLocation(rawData);
        case QRType.text:
          return QRData.text(rawData);
      }
    } catch (e) {
      return QRData.text(rawData); // Fallback a texto plano
    }
  }

  /// Determinar el tipo de QR basado en el contenido
  QRType determineQRType(String data) {
    if (data.startsWith('http://') || data.startsWith('https://')) {
      return QRType.url;
    }
    if (data.startsWith('WIFI:')) {
      return QRType.wifi;
    }
    if (data.startsWith('BEGIN:VCARD') || data.startsWith('MECARD:')) {
      return QRType.contact;
    }
    if (data.startsWith('smsto:') || data.startsWith('SMSTO:')) {
      return QRType.sms;
    }
    if (data.startsWith('mailto:')) {
      return QRType.email;
    }
    if (data.startsWith('tel:') || data.startsWith('TEL:')) {
      return QRType.phone;
    }
    if (data.startsWith('geo:')) {
      return QRType.location;
    }
    
    return QRType.text;
  }

  /// Inicializar detector nativo
  Future<void> _initializeNativeDetector() async {
    try {
      await _channel.invokeMethod('initialize');
    } catch (e) {
      // Canal nativo no disponible
      throw Exception('Detector nativo no disponible');
    }
  }

  /// Detectar QR con implementación nativa
  Future<List<QRResult>> _detectWithNative(
    String imagePath,
    QRDetectionMode mode,
    bool tryHarder,
  ) async {
    try {
      final result = await _channel.invokeMethod('detectQR', {
        'imagePath': imagePath,
        'mode': mode.name,
        'tryHarder': tryHarder,
      });
      
      final List<dynamic> qrList = result['qrCodes'] as List<dynamic>;
      
      return qrList.map((qrData) {
        final qr = Map<String, dynamic>.from(qrData);
        final rawData = qr['data'] as String;
        final type = determineQRType(rawData);
        
        return QRResult(
          data: rawData,
          decodedData: decodeQRData(rawData, type),
          type: type,
          confidence: (qr['confidence'] as num?)?.toDouble() ?? 1.0,
          boundingBox: _parseBoundingBox(qr['boundingBox']),
          cornerPoints: _parseCornerPoints(qr['cornerPoints']),
        );
      }).toList();
    } catch (e) {
      return [];
    }
  }

  /// Detectar QR con implementación básica
  Future<List<QRResult>> _detectWithBasic(
    String imagePath,
    QRDetectionMode mode,
  ) async {
    try {
      // Cargar y procesar imagen
      final imageFile = File(imagePath);
      final imageBytes = await imageFile.readAsBytes();
      final image = img.decodeImage(imageBytes);
      
      if (image == null) {
        throw Exception('No se pudo decodificar la imagen');
      }
      
      // Implementación básica de detección QR
      // En una implementación real, aquí se usaría una librería como zxing
      return await _basicQRDetection(image);
    } catch (e) {
      throw QRException('BASIC_DETECTION_ERROR', 'Error en detección básica: $e');
    }
  }

  /// Implementación básica de detección QR
  Future<List<QRResult>> _basicQRDetection(img.Image image) async {
    // Simulación de detección QR básica
    // En una implementación real, se usaría una librería de detección QR
    
    // Por ahora, retornamos una lista vacía
    // TODO: Implementar detección QR real con librería como zxing-dart
    return [];
  }

  /// Parsear bounding box desde datos nativos
  QRBoundingBox _parseBoundingBox(dynamic boxData) {
    if (boxData == null) {
      return const QRBoundingBox(x: 0, y: 0, width: 0, height: 0);
    }
    
    final box = Map<String, dynamic>.from(boxData);
    return QRBoundingBox(
      x: (box['x'] as num?)?.toDouble() ?? 0.0,
      y: (box['y'] as num?)?.toDouble() ?? 0.0,
      width: (box['width'] as num?)?.toDouble() ?? 0.0,
      height: (box['height'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// Parsear puntos de esquina desde datos nativos
  List<QRPoint> _parseCornerPoints(dynamic pointsData) {
    if (pointsData == null) return [];
    
    final List<dynamic> points = pointsData as List<dynamic>;
    return points.map((pointData) {
      final point = Map<String, dynamic>.from(pointData);
      return QRPoint(
        x: (point['x'] as num?)?.toDouble() ?? 0.0,
        y: (point['y'] as num?)?.toDouble() ?? 0.0,
      );
    }).toList();
  }

  /// Decodificar URL
  QRData _decodeURL(String data) {
    return QRData.url(data);
  }

  /// Decodificar WiFi
  QRData _decodeWiFi(String data) {
    // Formato: WIFI:T:WPA;S:MyNetwork;P:MyPassword;H:false;;
    final wifiPattern = RegExp(r'WIFI:T:([^;]*);S:([^;]*);P:([^;]*);H:([^;]*);');
    final match = wifiPattern.firstMatch(data);
    
    if (match != null) {
      return QRData.wifi(
        ssid: match.group(2) ?? '',
        password: match.group(3) ?? '',
        security: match.group(1) ?? 'WPA',
        hidden: match.group(4) == 'true',
      );
    }
    
    return QRData.text(data);
  }

  /// Decodificar contacto
  QRData _decodeContact(String data) {
    if (data.startsWith('BEGIN:VCARD')) {
      return _decodeVCard(data);
    } else if (data.startsWith('MECARD:')) {
      return _decodeMeCard(data);
    }
    
    return QRData.text(data);
  }

  /// Decodificar vCard
  QRData _decodeVCard(String data) {
    final lines = data.split('\n');
    String? name, phone, email, organization;
    
    for (final line in lines) {
      if (line.startsWith('FN:')) {
        name = line.substring(3);
      } else if (line.startsWith('TEL:')) {
        phone = line.substring(4);
      } else if (line.startsWith('EMAIL:')) {
        email = line.substring(6);
      } else if (line.startsWith('ORG:')) {
        organization = line.substring(4);
      }
    }
    
    return QRData.contact(
      name: name,
      phone: phone,
      email: email,
      organization: organization,
    );
  }

  /// Decodificar MeCard
  QRData _decodeMeCard(String data) {
    // Formato: MECARD:N:Doe,John;TEL:1234567890;EMAIL:john@example.com;;
    final nameMatch = RegExp(r'N:([^;]*)').firstMatch(data);
    final phoneMatch = RegExp(r'TEL:([^;]*)').firstMatch(data);
    final emailMatch = RegExp(r'EMAIL:([^;]*)').firstMatch(data);
    
    return QRData.contact(
      name: nameMatch?.group(1)?.replaceAll(',', ' '),
      phone: phoneMatch?.group(1),
      email: emailMatch?.group(1),
    );
  }

  /// Decodificar SMS
  QRData _decodeSMS(String data) {
    // Formato: smsto:1234567890:Mensaje
    final smsPattern = RegExp(r'smsto:([^:]*):?(.*)', caseSensitive: false);
    final match = smsPattern.firstMatch(data);
    
    if (match != null) {
      return QRData.sms(
        phoneNumber: match.group(1) ?? '',
        message: match.group(2) ?? '',
      );
    }
    
    return QRData.text(data);
  }

  /// Decodificar email
  QRData _decodeEmail(String data) {
    // Formato: mailto:email@example.com?subject=Subject&body=Body
    final uri = Uri.tryParse(data);
    
    if (uri != null && uri.scheme == 'mailto') {
      return QRData.email(
        email: uri.path,
        subject: uri.queryParameters['subject'],
        body: uri.queryParameters['body'],
      );
    }
    
    return QRData.text(data);
  }

  /// Decodificar teléfono
  QRData _decodePhone(String data) {
    // Formato: tel:+1234567890
    final phonePattern = RegExp(r'tel:([+0-9()-\s]*)', caseSensitive: false);
    final match = phonePattern.firstMatch(data);
    
    if (match != null) {
      return QRData.phone(match.group(1) ?? '');
    }
    
    return QRData.text(data);
  }

  /// Decodificar ubicación
  QRData _decodeLocation(String data) {
    // Formato: geo:latitude,longitude
    final geoPattern = RegExp(r'geo:([0-9.-]+),([0-9.-]+)');
    final match = geoPattern.firstMatch(data);
    
    if (match != null) {
      final lat = double.tryParse(match.group(1) ?? '');
      final lng = double.tryParse(match.group(2) ?? '');
      
      if (lat != null && lng != null) {
        return QRData.location(latitude: lat, longitude: lng);
      }
    }
    
    return QRData.text(data);
  }

  /// Limpiar recursos
  Future<void> dispose() async {
    try {
      await _channel.invokeMethod('dispose');
    } catch (e) {
      // Ignorar errores de limpieza
    }
    _isInitialized = false;
  }
}

/// Modos de detección QR
enum QRDetectionMode {
  fast('Rápido'),
  balanced('Balanceado'),
  accurate('Preciso');

  const QRDetectionMode(this.displayName);
  final String displayName;
}

/// Tipos de códigos QR
enum QRType {
  text('Texto'),
  url('URL'),
  wifi('WiFi'),
  contact('Contacto'),
  sms('SMS'),
  email('Email'),
  phone('Teléfono'),
  location('Ubicación');

  const QRType(this.displayName);
  final String displayName;
}

/// Resultado de detección QR
class QRResult {
  final String data;
  final QRData decodedData;
  final QRType type;
  final double confidence;
  final QRBoundingBox boundingBox;
  final List<QRPoint> cornerPoints;

  const QRResult({
    required this.data,
    required this.decodedData,
    required this.type,
    required this.confidence,
    required this.boundingBox,
    required this.cornerPoints,
  });

  bool get isHighConfidence => confidence > 0.8;
  bool get isMediumConfidence => confidence > 0.6;
  
  String get confidenceLevel {
    if (isHighConfidence) return 'Alta';
    if (isMediumConfidence) return 'Media';
    return 'Baja';
  }

  /// Convierte el resultado QR a un mapa para serialización
  Map<String, dynamic> toMap() {
    return {
      'data': data,
      'type': type.name,
      'confidence': confidence,
      'boundingBox': boundingBox.toMap(),
      'cornerPoints': cornerPoints.map((p) => p.toMap()).toList(),
    };
  }
}

/// Bounding box para códigos QR
class QRBoundingBox {
  final double x;
  final double y;
  final double width;
  final double height;

  const QRBoundingBox({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  double get area => width * height;
  
  double get centerX => x + width / 2;
  double get centerY => y + height / 2;

  /// Convierte el bounding box a un mapa para serialización
  Map<String, dynamic> toMap() {
    return {
      'x': x,
      'y': y,
      'width': width,
      'height': height,
    };
  }
}

/// Punto para esquinas de QR
class QRPoint {
  final double x;
  final double y;

  const QRPoint({
    required this.x,
    required this.y,
  });

  /// Convierte el punto a un mapa para serialización
  Map<String, dynamic> toMap() {
    return {
      'x': x,
      'y': y,
    };
  }
}

/// Datos decodificados de QR
abstract class QRData {
  const QRData();

  factory QRData.text(String text) = QRTextData;
  factory QRData.url(String url) = QRUrlData;
  factory QRData.wifi({
    required String ssid,
    required String password,
    required String security,
    required bool hidden,
  }) = QRWifiData;
  factory QRData.contact({
    String? name,
    String? phone,
    String? email,
    String? organization,
  }) = QRContactData;
  factory QRData.sms({
    required String phoneNumber,
    required String message,
  }) = QRSmsData;
  factory QRData.email({
    required String email,
    String? subject,
    String? body,
  }) = QREmailData;
  factory QRData.phone(String phoneNumber) = QRPhoneData;
  factory QRData.location({
    required double latitude,
    required double longitude,
  }) = QRLocationData;
}

/// Datos de texto
class QRTextData extends QRData {
  final String text;
  
  const QRTextData(this.text);
}

/// Datos de URL
class QRUrlData extends QRData {
  final String url;
  
  const QRUrlData(this.url);
}

/// Datos de WiFi
class QRWifiData extends QRData {
  final String ssid;
  final String password;
  final String security;
  final bool hidden;
  
  const QRWifiData({
    required this.ssid,
    required this.password,
    required this.security,
    required this.hidden,
  });
}

/// Datos de contacto
class QRContactData extends QRData {
  final String? name;
  final String? phone;
  final String? email;
  final String? organization;
  
  const QRContactData({
    this.name,
    this.phone,
    this.email,
    this.organization,
  });
}

/// Datos de SMS
class QRSmsData extends QRData {
  final String phoneNumber;
  final String message;
  
  const QRSmsData({
    required this.phoneNumber,
    required this.message,
  });
}

/// Datos de email
class QREmailData extends QRData {
  final String email;
  final String? subject;
  final String? body;
  
  const QREmailData({
    required this.email,
    this.subject,
    this.body,
  });
}

/// Datos de teléfono
class QRPhoneData extends QRData {
  final String phoneNumber;
  
  const QRPhoneData(this.phoneNumber);
}

/// Datos de ubicación
class QRLocationData extends QRData {
  final double latitude;
  final double longitude;
  
  const QRLocationData({
    required this.latitude,
    required this.longitude,
  });
}

/// Excepción personalizada para errores de QR
class QRException implements Exception {
  final String code;
  final String message;

  const QRException(this.code, this.message);

  @override
  String toString() => 'QRException($code): $message';
}