import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';

import 'package:camera/camera.dart';
import 'package:path_provider/path_provider.dart';
import '../models/document_type.dart' as models;
import '../models/capture_mode.dart';
import '../models/encrypted_record.dart';
import 'crypto_service.dart';
import 'database_service.dart';
import 'ocr_service.dart';
import 'qr_service.dart';
import 'image_processing_service.dart';

import 'keystore_service.dart';


/// Servicio principal que maneja el pipeline completo de captura
/// Coordina la captura de frente y reverso con cifrado automático
class CapturePipelineService {
  static final CapturePipelineService _instance = CapturePipelineService._internal();
  factory CapturePipelineService() => _instance;
  CapturePipelineService._internal();

  late final CryptoService _cryptoService;
  late final DatabaseService _databaseService;
  late final OCRService _ocrService;
  late final QRService _qrService;
  late final ImageProcessingService _imageProcessingService;

  late final KeystoreService _keystoreService;

  bool _isInitialized = false;
  final Map<String, CaptureSession> _activeSessions = {};

  /// Inicializa el servicio del pipeline
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      // Inicializar servicios dependientes
      _keystoreService = KeystoreService();
      
      // Verificar si las claves RSA existen, si no, generarlas
      final keysExist = await _keystoreService.areKeysGenerated();
      if (!keysExist) {
        await _keystoreService.generateRSAKeyPair();
      }
      
      _cryptoService = CryptoService(_keystoreService);
      _databaseService = DatabaseService();
      
      await _databaseService.initialize();
      
      _ocrService = OCRService();
      await _ocrService.initialize();
      
      _qrService = QRService();
      await _qrService.initialize();
      
      _imageProcessingService = ImageProcessingService();
      

      
      _isInitialized = true;
    } catch (e) {
      throw CaptureException('Error inicializando pipeline: $e');
    }
  }

  /// Inicia una nueva sesión de captura
  Future<String> startCaptureSession({
    required models.DocumentType documentType,
    required CaptureMode captureMode,
    Map<String, dynamic>? metadata,
  }) async {
    if (!_isInitialized) {
      throw CaptureException('Pipeline no inicializado');
    }

    final sessionId = _generateSessionId();
    final session = CaptureSession(
      id: sessionId,
      documentType: documentType,
      captureMode: captureMode,
      metadata: metadata ?? {},
      createdAt: DateTime.now(),
    );

    _activeSessions[sessionId] = session;
    return sessionId;
  }

  /// Procesa una imagen capturada
  Future<CaptureResult> processCapture({
    required String sessionId,
    required XFile imageFile,
    required CaptureSide side,
    bool autoEnhance = true,
    bool correctPerspective = true,
  }) async {
    final session = _activeSessions[sessionId];
    if (session == null) {
      throw CaptureException('Sesión no encontrada: $sessionId');
    }

    try {
      // 1. Cargar y procesar imagen
      final imageBytes = await imageFile.readAsBytes();
      Uint8List processedImage = imageBytes;

      if (autoEnhance || correctPerspective) {
        // Guardar imagen temporalmente para procesamiento
        final tempFile = await _saveTempImage(imageBytes);
        
        // Procesar imagen usando ImageProcessingService
        final processingResult = await _imageProcessingService.processImage(
          tempFile.path,
          session.documentType,
          options: ProcessingOptions(
            enhance: autoEnhance,
            enhancementLevel: EnhancementLevel.medium,
            perspectiveCorrection: correctPerspective,
          ),
        );
        
        // Leer imagen procesada
        final processedFile = File(processingResult.processedPath);
        processedImage = await processedFile.readAsBytes();
        
        // Limpiar archivos temporales
        await tempFile.delete();
        await processedFile.delete();
      }

      // 2. Los filtros específicos ya se aplicaron en processImage

      // 3. Procesar según el modo de captura
      final extractedData = await _extractData(
        processedImage,
        session.captureMode,
        session.documentType,
      );

      // 4. Crear resultado de captura
      final result = CaptureResult(
        sessionId: sessionId,
        side: side,
        originalImage: imageBytes,
        processedImage: processedImage,
        extractedData: extractedData,
        timestamp: DateTime.now(),
        quality: await _assessImageQuality(processedImage),
      );

      // 5. Actualizar sesión
      session.addResult(side, result);

      // 6. Si la sesión está completa, cifrar y guardar
      if (session.isComplete()) {
        await _completeSession(session);
      }

      return result;
    } catch (e) {
      throw CaptureException('Error procesando captura: $e');
    }
  }

  /// Completa una sesión de captura y guarda los datos cifrados
  Future<EncryptedRecord> _completeSession(CaptureSession session) async {
    try {
      // 1. Preparar datos para cifrado
      final recordData = {
        'session_id': session.id,
        'document_type': session.documentType.toString(),
        'capture_mode': session.captureMode.toString(),
        'metadata': session.metadata,
        'created_at': session.createdAt.toIso8601String(),
        'results': session.results.map((side, result) => MapEntry(
          side.toString(),
          {
            'original_image': result.originalImage,
            'processed_image': result.processedImage,
            'extracted_data': result.extractedData,
            'timestamp': result.timestamp.toIso8601String(),
            'quality': result.quality.toMap(),
          },
        )),
      };

      // 2. Cifrar datos usando encryptImageData
      final recordDataJson = json.encode(recordData);
      final encryptionResult = await _cryptoService.encryptImageData(
        imageData: Uint8List.fromList(recordDataJson.codeUnits),
        metadata: {
          'session_id': session.id,
          'document_type': session.documentType.toString(),
          'capture_mode': session.captureMode.toString(),
          'created_at': session.createdAt.toIso8601String(),
          ...session.metadata,
        },
      );
      
      if (!encryptionResult.success) {
        throw CaptureException('Error cifrando datos: ${encryptionResult.error}');
      }

      // 3. Crear registro usando los datos cifrados
      final now = DateTime.now();
      final record = EncryptedRecord(
        id: _generateRecordId(),
        timestamp: now.millisecondsSinceEpoch,
        recordType: 'capture_record',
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
      
      await _databaseService.insertEncryptedRecord(record);

      // 4. Limpiar sesión activa
      _activeSessions.remove(session.id);

      return record;
    } catch (e) {
      throw CaptureException('Error completando sesión: $e');
    }
  }



  /// Extrae datos según el modo de captura
  Future<Map<String, dynamic>> _extractData(
    Uint8List imageBytes,
    CaptureMode captureMode,
    models.DocumentType documentType,
  ) async {
    final extractedData = <String, dynamic>{};

    switch (captureMode) {
      case CaptureMode.automatic:
        // En modo automático, procesar OCR
        // Primero guardar la imagen temporalmente
        final tempFile = await _saveTempImage(imageBytes);
        final ocrResult = await _ocrService.processImage(
          tempFile.path,
          mode: OCRMode.balanced,
        );
        extractedData['ocr'] = ocrResult.toMap();

        // Extraer datos específicos del documento
        if (documentType == models.DocumentType.ine) {
          final ineData = await _ocrService.extractINEData(tempFile.path);
          extractedData['ine_data'] = ineData.toMap();
        } else if (documentType == models.DocumentType.passport) {
          final passportData = await _ocrService.extractPassportData(tempFile.path);
          extractedData['passport_data'] = passportData.toMap();
        }
        // Limpiar archivo temporal
        await tempFile.delete();
        break;

      case CaptureMode.manual:
        // En modo manual, solo detectar QR
        // Primero guardar la imagen temporalmente
        final tempFile = await _saveTempImage(imageBytes);
        final qrResults = await _qrService.detectQRCodes(
          tempFile.path,
          mode: QRDetectionMode.balanced,
        );
        extractedData['qr_codes'] = qrResults.map((qr) => qr.toMap()).toList();
        // Limpiar archivo temporal
        await tempFile.delete();
        break;

      case CaptureMode.guided:
        // Procesar tanto OCR como QR
        // Primero guardar la imagen temporalmente
        final tempFile = await _saveTempImage(imageBytes);
        final ocrResult = await _ocrService.processImage(
          tempFile.path,
          mode: OCRMode.fast,
        );
        final qrResults = await _qrService.detectQRCodes(
          tempFile.path,
          mode: QRDetectionMode.fast,
        );
        
        extractedData['ocr'] = ocrResult.toMap();
        extractedData['qr_codes'] = qrResults.map((qr) => qr.toMap()).toList();
        
        // Datos específicos del documento
        if (documentType == models.DocumentType.ine) {
          final ineData = await _ocrService.extractINEData(tempFile.path);
          extractedData['ine_data'] = ineData.toMap();
        } else if (documentType == models.DocumentType.passport) {
          final passportData = await _ocrService.extractPassportData(tempFile.path);
          extractedData['passport_data'] = passportData.toMap();
        }
        // Limpiar archivo temporal
        await tempFile.delete();
        break;
    }

    return extractedData;
  }

  /// Evalúa la calidad de la imagen
  Future<ImageQuality> _assessImageQuality(Uint8List imageBytes) async {
    // Implementación básica de evaluación de calidad
    // En una implementación real, se usarían algoritmos más sofisticados
    
    final size = imageBytes.length;
    double sharpnessScore = 0.8; // Placeholder
    double brightnessScore = 0.7; // Placeholder
    double contrastScore = 0.9; // Placeholder
    
    // Calcular puntuación general
    final overallScore = (sharpnessScore + brightnessScore + contrastScore) / 3;
    
    QualityLevel level;
    if (overallScore >= 0.8) {
      level = QualityLevel.excellent;
    } else if (overallScore >= 0.6) {
      level = QualityLevel.good;
    } else if (overallScore >= 0.4) {
      level = QualityLevel.fair;
    } else {
      level = QualityLevel.poor;
    }
    
    return ImageQuality(
      level: level,
      overallScore: overallScore,
      sharpnessScore: sharpnessScore,
      brightnessScore: brightnessScore,
      contrastScore: contrastScore,
      fileSize: size,
    );
  }

  /// Obtiene el estado de una sesión
  CaptureSession? getSession(String sessionId) {
    return _activeSessions[sessionId];
  }

  /// Cancela una sesión activa
  void cancelSession(String sessionId) {
    _activeSessions.remove(sessionId);
  }

  /// Obtiene todas las sesiones activas
  List<CaptureSession> getActiveSessions() {
    return _activeSessions.values.toList();
  }

  /// Guarda temporalmente los bytes de imagen como archivo
  Future<File> _saveTempImage(Uint8List imageBytes) async {
    final tempDir = await getTemporaryDirectory();
    final tempFile = File('${tempDir.path}/temp_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await tempFile.writeAsBytes(imageBytes);
    return tempFile;
  }



  /// Limpia sesiones expiradas
  void cleanupExpiredSessions({Duration? maxAge}) {
    final cutoff = DateTime.now().subtract(maxAge ?? const Duration(hours: 1));
    _activeSessions.removeWhere((_, session) => session.createdAt.isBefore(cutoff));
  }

  String _generateSessionId() {
    return 'session_${DateTime.now().millisecondsSinceEpoch}_${_activeSessions.length}';
  }

  String _generateRecordId() {
    return 'record_${DateTime.now().millisecondsSinceEpoch}_${DateTime.now().microsecond}';
  }

  /// Libera recursos
  Future<void> dispose() async {
    _activeSessions.clear();
    _isInitialized = false;
  }
}

/// Sesión de captura que mantiene el estado durante el proceso
class CaptureSession {
  final String id;
  final models.DocumentType documentType;
  final CaptureMode captureMode;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;
  final Map<CaptureSide, CaptureResult> results = {};

  CaptureSession({
    required this.id,
    required this.documentType,
    required this.captureMode,
    required this.metadata,
    required this.createdAt,
  });

  void addResult(CaptureSide side, CaptureResult result) {
    results[side] = result;
  }

  bool isComplete() {
    // Para documentos que requieren ambos lados
    if (documentType.requiresBothSides) {
      return results.containsKey(CaptureSide.front) && 
             results.containsKey(CaptureSide.back);
    }
    // Para documentos de un solo lado
    return results.containsKey(CaptureSide.front);
  }

  bool hasSide(CaptureSide side) {
    return results.containsKey(side);
  }

  CaptureResult? getResult(CaptureSide side) {
    return results[side];
  }
}

/// Resultado de una captura individual
class CaptureResult {
  final String sessionId;
  final CaptureSide side;
  final Uint8List originalImage;
  final Uint8List processedImage;
  final Map<String, dynamic> extractedData;
  final DateTime timestamp;
  final ImageQuality quality;

  CaptureResult({
    required this.sessionId,
    required this.side,
    required this.originalImage,
    required this.processedImage,
    required this.extractedData,
    required this.timestamp,
    required this.quality,
  });

  Map<String, dynamic> toMap() {
    return {
      'session_id': sessionId,
      'side': side.toString(),
      'original_image_size': originalImage.length,
      'processed_image_size': processedImage.length,
      'extracted_data': extractedData,
      'timestamp': timestamp.toIso8601String(),
      'quality': quality.toMap(),
    };
  }
}

/// Lados de captura
enum CaptureSide {
  front,
  back,
}

/// Calidad de imagen evaluada
class ImageQuality {
  final QualityLevel level;
  final double overallScore;
  final double sharpnessScore;
  final double brightnessScore;
  final double contrastScore;
  final int fileSize;

  ImageQuality({
    required this.level,
    required this.overallScore,
    required this.sharpnessScore,
    required this.brightnessScore,
    required this.contrastScore,
    required this.fileSize,
  });

  Map<String, dynamic> toMap() {
    return {
      'level': level.toString(),
      'overall_score': overallScore,
      'sharpness_score': sharpnessScore,
      'brightness_score': brightnessScore,
      'contrast_score': contrastScore,
      'file_size': fileSize,
    };
  }
}

/// Niveles de calidad
enum QualityLevel {
  excellent,
  good,
  fair,
  poor,
}

/// Excepción del pipeline de captura
class CaptureException implements Exception {
  final String message;
  final dynamic originalError;
  final StackTrace? stackTrace;

  CaptureException(this.message, [this.originalError, this.stackTrace]);

  @override
  String toString() {
    return 'CaptureException: $message${originalError != null ? ' ($originalError)' : ''}';
  }
}



/// Extensión para DocumentType
extension DocumentTypeExtension on models.DocumentType {
  bool get requiresBothSides {
    switch (this) {
      case models.DocumentType.ine:
      case models.DocumentType.license:
        return true;
      case models.DocumentType.passport:
      case models.DocumentType.other:
        return false;
    }
  }
}