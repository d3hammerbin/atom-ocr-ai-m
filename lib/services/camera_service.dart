import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'crypto_service.dart';
import 'database_service.dart';
import '../models/encrypted_record.dart';
import '../models/document_type.dart';
import '../models/capture_mode.dart';

/// Servicio para manejar operaciones de cámara y captura de imágenes
class CameraService {
  final CryptoService _cryptoService;
  final DatabaseService _databaseService;
  final Uuid _uuid = const Uuid();

  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _currentCameraIndex = 0;
  FlashMode _currentFlashMode = FlashMode.auto;

  CameraService({
    required CryptoService cryptoService,
    required DatabaseService databaseService,
  })  : _cryptoService = cryptoService,
        _databaseService = databaseService;

  /// Inicializar el servicio de cámara
  Future<void> initialize() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        throw const CameraException('NO_CAMERAS', 'No se encontraron cámaras disponibles');
      }
    } catch (e) {
      throw CameraException('INIT_ERROR', 'Error al inicializar cámaras: $e');
    }
  }

  /// Obtener el controlador de cámara actual
  CameraController? get controller => _controller;

  /// Verificar si hay cámaras disponibles
  bool get hasCameras => _cameras.isNotEmpty;

  /// Obtener el número de cámaras disponibles
  int get cameraCount => _cameras.length;

  /// Obtener la cámara actual
  CameraDescription? get currentCamera {
    if (_currentCameraIndex < _cameras.length) {
      return _cameras[_currentCameraIndex];
    }
    return null;
  }

  /// Obtener el modo de flash actual
  FlashMode get currentFlashMode => _currentFlashMode;

  /// Verificar si la cámara está inicializada
  bool get isInitialized => _controller?.value.isInitialized ?? false;

  /// Inicializar controlador de cámara
  Future<CameraController> initializeController() async {
    if (_cameras.isEmpty) {
      await initialize();
    }

    if (_cameras.isEmpty) {
      throw const CameraException('NO_CAMERAS', 'No hay cámaras disponibles');
    }

    // Disponer del controlador anterior si existe
    await _controller?.dispose();

    // Crear nuevo controlador
    _controller = CameraController(
      _cameras[_currentCameraIndex],
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await _controller!.initialize();
      await _controller!.setFlashMode(_currentFlashMode);
      return _controller!;
    } catch (e) {
      await _controller?.dispose();
      _controller = null;
      throw CameraException('CONTROLLER_ERROR', 'Error al inicializar controlador: $e');
    }
  }

  /// Cambiar a la siguiente cámara disponible
  Future<CameraController> switchCamera() async {
    if (_cameras.length <= 1) {
      throw const CameraException('SWITCH_ERROR', 'No hay otras cámaras disponibles');
    }

    _currentCameraIndex = (_currentCameraIndex + 1) % _cameras.length;
    return await initializeController();
  }

  /// Alternar modo de flash
  Future<void> toggleFlash() async {
    if (_controller == null || !_controller!.value.isInitialized) {
      throw const CameraException('FLASH_ERROR', 'Cámara no inicializada');
    }

    switch (_currentFlashMode) {
      case FlashMode.off:
        _currentFlashMode = FlashMode.auto;
        break;
      case FlashMode.auto:
        _currentFlashMode = FlashMode.always;
        break;
      case FlashMode.always:
        _currentFlashMode = FlashMode.torch;
        break;
      case FlashMode.torch:
        _currentFlashMode = FlashMode.off;
        break;
    }

    await _controller!.setFlashMode(_currentFlashMode);
  }

  /// Establecer modo de flash específico
  Future<void> setFlashMode(FlashMode mode) async {
    if (_controller == null || !_controller!.value.isInitialized) {
      throw const CameraException('FLASH_ERROR', 'Cámara no inicializada');
    }

    _currentFlashMode = mode;
    await _controller!.setFlashMode(mode);
  }

  /// Capturar imagen y procesarla
  Future<CaptureResult> captureImage({
    required DocumentType documentType,
    required CaptureMode captureMode,
    Map<String, dynamic>? additionalMetadata,
  }) async {
    if (_controller == null || !_controller!.value.isInitialized) {
      throw const CameraException('CAPTURE_ERROR', 'Cámara no inicializada');
    }

    try {
      // Capturar imagen
      final XFile imageFile = await _controller!.takePicture();
      
      // Leer bytes de la imagen
      final Uint8List imageBytes = await imageFile.readAsBytes();
      
      // Procesar imagen
      final processedImage = await _processImage(
        imageBytes,
        documentType: documentType,
        captureMode: captureMode,
      );
      
      // Crear metadatos
      final metadata = await _createMetadata(
        documentType: documentType,
        captureMode: captureMode,
        originalSize: imageBytes.length,
        processedSize: processedImage.length,
        additionalMetadata: additionalMetadata,
      );
      
      // Cifrar y guardar
      final encryptedRecord = await _encryptAndSave(
        imageData: processedImage,
        metadata: metadata,
        recordType: _getRecordType(documentType, captureMode),
      );
      
      // Guardar archivo temporal para revisión
      final tempPath = await _saveTempFile(processedImage);
      
      return CaptureResult(
        recordId: encryptedRecord.id,
        tempImagePath: tempPath,
        metadata: metadata,
        originalSize: imageBytes.length,
        processedSize: processedImage.length,
      );
    } catch (e) {
      throw CameraException('CAPTURE_ERROR', 'Error al capturar imagen: $e');
    }
  }

  /// Procesar imagen capturada
  Future<Uint8List> _processImage(
    Uint8List imageBytes, {
    required DocumentType documentType,
    required CaptureMode captureMode,
  }) async {
    try {
      // Decodificar imagen
      final img.Image? image = img.decodeImage(imageBytes);
      if (image == null) {
        throw Exception('No se pudo decodificar la imagen');
      }

      img.Image processedImage = image;

      // Aplicar procesamiento según el tipo de documento
      switch (documentType) {
        case DocumentType.ine:
          processedImage = _processINEImage(processedImage, captureMode);
          break;
        case DocumentType.passport:
          processedImage = _processPassportImage(processedImage);
          break;
        case DocumentType.license:
          processedImage = _processLicenseImage(processedImage);
          break;
        case DocumentType.other:
          processedImage = _processGenericDocument(processedImage);
          break;
      }

      // Aplicar mejoras generales
      processedImage = _enhanceImage(processedImage);

      // Codificar imagen procesada
      final processedBytes = Uint8List.fromList(
        img.encodeJpg(processedImage, quality: 95),
      );

      return processedBytes;
    } catch (e) {
      throw Exception('Error al procesar imagen: $e');
    }
  }

  /// Procesar imagen de INE
  img.Image _processINEImage(img.Image image, CaptureMode mode) {
    // Redimensionar para optimizar OCR
    const targetWidth = 1200;
    final aspectRatio = image.height / image.width;
    final targetHeight = (targetWidth * aspectRatio).round();
    
    img.Image processed = img.copyResize(
      image,
      width: targetWidth,
      height: targetHeight,
      interpolation: img.Interpolation.cubic,
    );

    // Aplicar corrección de perspectiva si es necesario
    if (mode == CaptureMode.automatic) {
      processed = _correctPerspective(processed);
    }

    return processed;
  }



  /// Procesar imagen de pasaporte
  img.Image _processPassportImage(img.Image image) {
    // Redimensionar manteniendo calidad para MRZ
    const targetWidth = 1000;
    final aspectRatio = image.height / image.width;
    final targetHeight = (targetWidth * aspectRatio).round();
    
    return img.copyResize(
      image,
      width: targetWidth,
      height: targetHeight,
      interpolation: img.Interpolation.cubic,
    );
  }

  /// Procesar imagen de licencia
  img.Image _processLicenseImage(img.Image image) {
    // Similar al INE pero con ajustes específicos
    const targetWidth = 1100;
    final aspectRatio = image.height / image.width;
    final targetHeight = (targetWidth * aspectRatio).round();
    
    return img.copyResize(
      image,
      width: targetWidth,
      height: targetHeight,
      interpolation: img.Interpolation.cubic,
    );
  }

  /// Procesar documento genérico
  img.Image _processGenericDocument(img.Image image) {
    // Procesamiento básico para documentos no específicos
    const maxWidth = 1500;
    if (image.width > maxWidth) {
      final aspectRatio = image.height / image.width;
      final targetHeight = (maxWidth * aspectRatio).round();
      
      return img.copyResize(
        image,
        width: maxWidth,
        height: targetHeight,
        interpolation: img.Interpolation.cubic,
      );
    }
    return image;
  }

  /// Mejorar calidad de imagen
  img.Image _enhanceImage(img.Image image) {
    // Ajustar contraste y brillo
    img.Image enhanced = img.adjustColor(
      image,
      contrast: 1.1,
      brightness: 1.05,
    );

    // Aplicar nitidez suave
    enhanced = img.convolution(
      enhanced,
      filter: [
        0, -1, 0,
        -1, 5, -1,
        0, -1, 0,
      ],
      div: 1,
    );

    return enhanced;
  }

  /// Corrección básica de perspectiva
  img.Image _correctPerspective(img.Image image) {
    // Implementación básica - en una versión completa se usaría
    // detección de bordes y transformación de perspectiva
    return image;
  }

  /// Crear metadatos de captura
  Future<Map<String, dynamic>> _createMetadata({
    required DocumentType documentType,
    required CaptureMode captureMode,
    required int originalSize,
    required int processedSize,
    Map<String, dynamic>? additionalMetadata,
  }) async {
    final camera = currentCamera;
    
    return {
      'documentType': documentType.name,
      'captureMode': captureMode.name,
      'timestamp': DateTime.now().toIso8601String(),
      'camera': {
        'name': camera?.name ?? 'unknown',
        'lensDirection': camera?.lensDirection.name ?? 'unknown',
        'sensorOrientation': camera?.sensorOrientation ?? 0,
      },
      'flash': _currentFlashMode.name,
      'processing': {
        'originalSize': originalSize,
        'processedSize': processedSize,
        'compressionRatio': originalSize > 0 ? processedSize / originalSize : 0,
      },
      'device': {
        'platform': Platform.operatingSystem,
        'version': Platform.operatingSystemVersion,
      },
      'app': {
        'version': '1.0.0', // Obtener de package_info en implementación real
        'buildNumber': '1',
      },
      ...?additionalMetadata,
    };
  }

  /// Cifrar y guardar imagen
  Future<EncryptedRecord> _encryptAndSave({
    required Uint8List imageData,
    required Map<String, dynamic> metadata,
    required String recordType,
  }) async {
    try {
      // Cifrar datos de imagen
      final encryptionResult = await _cryptoService.encryptImageData(
        imageData: imageData,
        metadata: metadata,
      );

      if (!encryptionResult.success) {
        throw Exception('Error cifrando imagen: ${encryptionResult.error}');
      }

      // Crear registro cifrado
      final now = DateTime.now();
      final record = EncryptedRecord(
        id: _uuid.v4(),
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
      await _databaseService.insertEncryptedRecord(record);

      return record;
    } catch (e) {
      throw Exception('Error al cifrar y guardar: $e');
    }
  }

  /// Guardar archivo temporal para revisión
  Future<String> _saveTempFile(Uint8List imageData) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final fileName = '${_uuid.v4()}.jpg';
      final filePath = '${tempDir.path}${Platform.pathSeparator}$fileName';
      
      final file = File(filePath);
      await file.writeAsBytes(imageData);
      
      return filePath;
    } catch (e) {
      throw Exception('Error al guardar archivo temporal: $e');
    }
  }

  /// Obtener tipo de registro según documento y modo
  String _getRecordType(DocumentType documentType, CaptureMode captureMode) {
    final docType = documentType.name.toUpperCase();
    final mode = captureMode.name.toUpperCase();
    return '${docType}_$mode';
  }

  /// Limpiar archivos temporales
  Future<void> cleanupTempFiles() async {
    try {
      final tempDir = await getTemporaryDirectory();
      final files = tempDir.listSync();
      
      for (final file in files) {
        if (file is File && file.path.endsWith('.jpg')) {
          final stat = await file.stat();
          final age = DateTime.now().difference(stat.modified);
          
          // Eliminar archivos temporales de más de 1 hora
          if (age.inHours > 1) {
            await file.delete();
          }
        }
      }
    } catch (e) {
      // Ignorar errores de limpieza
    }
  }

  /// Disponer recursos
  Future<void> dispose() async {
    await _controller?.dispose();
    _controller = null;
  }
}



/// Resultado de captura
class CaptureResult {
  final String recordId;
  final String tempImagePath;
  final Map<String, dynamic> metadata;
  final int originalSize;
  final int processedSize;

  const CaptureResult({
    required this.recordId,
    required this.tempImagePath,
    required this.metadata,
    required this.originalSize,
    required this.processedSize,
  });

  double get compressionRatio {
    return originalSize > 0 ? processedSize / originalSize : 0;
  }

  String get formattedOriginalSize {
    return _formatBytes(originalSize);
  }

  String get formattedProcessedSize {
    return _formatBytes(processedSize);
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// Excepción personalizada para errores de cámara
class CameraException implements Exception {
  final String code;
  final String message;

  const CameraException(this.code, this.message);

  @override
  String toString() => 'CameraException($code): $message';
}