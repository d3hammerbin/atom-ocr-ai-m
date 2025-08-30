import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;

import '../models/document_type.dart';

/// Servicio para reconocimiento óptico de caracteres (OCR)
class OCRService {
  static const MethodChannel _channel = MethodChannel('atom_ocr_ai/ocr');
  
  bool _isInitialized = false;
  String? _tessdataPath;

  /// Inicializar el servicio OCR
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      // Copiar archivos de tessdata si no existen
      await _copyTessdataFiles();
      
      // Inicializar Tesseract
      await _initializeTesseract();
      
      _isInitialized = true;
    } catch (e) {
      throw OCRException('INIT_ERROR', 'Error al inicializar OCR: $e');
    }
  }

  /// Verificar si el servicio está inicializado
  bool get isInitialized => _isInitialized;

  /// Procesar imagen y extraer texto
  Future<OCRResult> processImage(
    String imagePath, {
    DocumentType documentType = DocumentType.other,
    String language = 'spa+eng',
    OCRMode mode = OCRMode.accurate,
  }) async {
    if (!_isInitialized) {
      await initialize();
    }

    try {
      final startTime = DateTime.now();
      
      // Configurar parámetros según el tipo de documento
      final config = _getOCRConfig(documentType, mode);
      
      // Procesar imagen con OCR
      final result = await _performOCR(
        imagePath: imagePath,
        language: language,
        config: config,
      );
      
      final processingTime = DateTime.now().difference(startTime);
      
      // Post-procesar resultado según el tipo de documento
      final processedResult = _postProcessResult(
        result,
        documentType,
        processingTime,
      );
      
      return processedResult;
    } catch (e) {
      throw OCRException('PROCESS_ERROR', 'Error al procesar imagen: $e');
    }
  }

  /// Extraer datos específicos de INE
  Future<INEData> extractINEData(String imagePath, {bool isFront = true}) async {
    try {
      final ocrResult = await processImage(
        imagePath,
        documentType: DocumentType.ine,
        mode: OCRMode.accurate,
      );
      
      if (isFront) {
        return _extractINEFrontData(ocrResult.text);
      } else {
        return _extractINEBackData(ocrResult.text);
      }
    } catch (e) {
      throw OCRException('INE_EXTRACT_ERROR', 'Error al extraer datos de INE: $e');
    }
  }

  /// Extraer datos de pasaporte
  Future<PassportData> extractPassportData(String imagePath) async {
    try {
      final ocrResult = await processImage(
        imagePath,
        documentType: DocumentType.passport,
        mode: OCRMode.accurate,
      );
      
      return _extractPassportData(ocrResult.text);
    } catch (e) {
      throw OCRException('PASSPORT_EXTRACT_ERROR', 'Error al extraer datos de pasaporte: $e');
    }
  }

  /// Copiar archivos de tessdata
  Future<void> _copyTessdataFiles() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final tessdataDir = Directory(path.join(appDir.path, 'tessdata'));
      
      if (!await tessdataDir.exists()) {
        await tessdataDir.create(recursive: true);
      }
      
      _tessdataPath = tessdataDir.path;
      
      // Lista de archivos de idioma necesarios
      final languageFiles = ['spa.traineddata', 'eng.traineddata'];
      
      for (final fileName in languageFiles) {
        final targetFile = File(path.join(tessdataDir.path, fileName));
        
        if (!await targetFile.exists()) {
          try {
            final assetData = await rootBundle.load('assets/tessdata/$fileName');
            await targetFile.writeAsBytes(assetData.buffer.asUint8List());
          } catch (e) {
            // Si no existe el asset, continuar sin error
            // Archivo de idioma no encontrado: $fileName
          }
        }
      }
    } catch (e) {
      throw Exception('Error al copiar archivos tessdata: $e');
    }
  }

  /// Inicializar Tesseract
  Future<void> _initializeTesseract() async {
    try {
      await _channel.invokeMethod('initialize', {
        'tessdataPath': _tessdataPath,
        'language': 'spa+eng',
      });
    } catch (e) {
      // Fallback a implementación básica si no hay canal nativo
      // Canal nativo no disponible, usando implementación básica
    }
  }

  /// Obtener configuración de OCR según tipo de documento
  Map<String, dynamic> _getOCRConfig(DocumentType documentType, OCRMode mode) {
    final baseConfig = {
      'pageSegMode': 6, // PSM_UNIFORM_BLOCK
      'engineMode': 1, // OEM_LSTM_ONLY
    };
    
    switch (documentType) {
      case DocumentType.ine:
        return {
          ...baseConfig,
          'pageSegMode': 6,
          'whitelist': 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 .,/-',
          'dpi': 300,
        };
      case DocumentType.passport:
        return {
          ...baseConfig,
          'pageSegMode': 7, // PSM_SINGLE_TEXT_LINE para MRZ
          'whitelist': 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789<',
          'dpi': 300,
        };
      case DocumentType.license:
        return {
          ...baseConfig,
          'pageSegMode': 6,
          'whitelist': 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 .,/-',
          'dpi': 300,
        };
      default:
        return baseConfig;
    }
  }

  /// Realizar OCR en la imagen
  Future<Map<String, dynamic>> _performOCR({
    required String imagePath,
    required String language,
    required Map<String, dynamic> config,
  }) async {
    try {
      // Intentar usar canal nativo primero
      final result = await _channel.invokeMethod('processImage', {
        'imagePath': imagePath,
        'language': language,
        'config': config,
      });
      
      return Map<String, dynamic>.from(result);
    } catch (e) {
      // Fallback a implementación básica
      return await _basicOCR(imagePath);
    }
  }

  /// Implementación básica de OCR (fallback)
  Future<Map<String, dynamic>> _basicOCR(String imagePath) async {
    // Implementación básica que simula OCR
    // En una implementación real, aquí se usaría una librería de OCR
    return {
      'text': 'Texto extraído (implementación básica)',
      'confidence': 0.5,
      'words': [],
      'blocks': [],
    };
  }

  /// Post-procesar resultado de OCR
  OCRResult _postProcessResult(
    Map<String, dynamic> rawResult,
    DocumentType documentType,
    Duration processingTime,
  ) {
    final text = rawResult['text'] as String? ?? '';
    final confidence = (rawResult['confidence'] as num?)?.toDouble() ?? 0.0;
    
    // Limpiar texto
    final cleanedText = _cleanText(text, documentType);
    
    // Extraer palabras y bloques
    final words = _extractWords(rawResult['words'] as List? ?? []);
    final blocks = _extractBlocks(rawResult['blocks'] as List? ?? []);
    
    return OCRResult(
      text: cleanedText,
      originalText: text,
      confidence: confidence,
      words: words,
      blocks: blocks,
      processingTime: processingTime,
      documentType: documentType,
    );
  }

  /// Limpiar texto según tipo de documento
  String _cleanText(String text, DocumentType documentType) {
    String cleaned = text;
    
    // Limpieza general
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' '); // Múltiples espacios
    cleaned = cleaned.trim();
    
    switch (documentType) {
      case DocumentType.ine:
        // Limpiar caracteres específicos de INE
        cleaned = cleaned.replaceAll(RegExp(r'[^a-zA-ZáéíóúüñÁÉÍÓÚÜÑ0-9\s.,/-]'), '');
        break;
      case DocumentType.passport:
        // Para pasaportes, mantener solo caracteres MRZ válidos
        cleaned = cleaned.replaceAll(RegExp(r'[^A-Z0-9<\s]'), '');
        break;
      default:
        break;
    }
    
    return cleaned;
  }

  /// Extraer palabras del resultado
  List<OCRWord> _extractWords(List<dynamic> wordsData) {
    return wordsData.map((wordData) {
      final word = Map<String, dynamic>.from(wordData);
      return OCRWord(
        text: word['text'] as String? ?? '',
        confidence: (word['confidence'] as num?)?.toDouble() ?? 0.0,
        boundingBox: _extractBoundingBox(word['boundingBox']),
      );
    }).toList();
  }

  /// Extraer bloques del resultado
  List<OCRBlock> _extractBlocks(List<dynamic> blocksData) {
    return blocksData.map((blockData) {
      final block = Map<String, dynamic>.from(blockData);
      return OCRBlock(
        text: block['text'] as String? ?? '',
        confidence: (block['confidence'] as num?)?.toDouble() ?? 0.0,
        boundingBox: _extractBoundingBox(block['boundingBox']),
        words: _extractWords(block['words'] as List? ?? []),
      );
    }).toList();
  }

  /// Extraer bounding box
  OCRBoundingBox _extractBoundingBox(dynamic boxData) {
    if (boxData == null) {
      return const OCRBoundingBox(x: 0, y: 0, width: 0, height: 0);
    }
    
    final box = Map<String, dynamic>.from(boxData);
    return OCRBoundingBox(
      x: (box['x'] as num?)?.toDouble() ?? 0.0,
      y: (box['y'] as num?)?.toDouble() ?? 0.0,
      width: (box['width'] as num?)?.toDouble() ?? 0.0,
      height: (box['height'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// Extraer datos del frente de INE
  INEData _extractINEFrontData(String text) {
    // Patrones regex para extraer información del INE
    final namePattern = RegExp(r'NOMBRE[\s:]*([A-ZÁÉÍÓÚÜÑ\s]+)', caseSensitive: false);
    final curpPattern = RegExp(r'CURP[\s:]*([A-Z0-9]{18})', caseSensitive: false);
    final electorKeyPattern = RegExp(r'CLAVE DE ELECTOR[\s:]*([A-Z0-9]+)', caseSensitive: false);
    
    final nameMatch = namePattern.firstMatch(text);
    final curpMatch = curpPattern.firstMatch(text);
    final electorKeyMatch = electorKeyPattern.firstMatch(text);
    
    return INEData(
      name: nameMatch?.group(1)?.trim(),
      curp: curpMatch?.group(1)?.trim(),
      electorKey: electorKeyMatch?.group(1)?.trim(),
      isFront: true,
    );
  }

  /// Extraer datos del reverso de INE
  INEData _extractINEBackData(String text) {
    // Patrones para el reverso del INE
    final addressPattern = RegExp(r'DOMICILIO[\s:]*([A-ZÁÉÍÓÚÜÑ0-9\s.,/-]+)', caseSensitive: false);
    final birthDatePattern = RegExp(r'FECHA DE NACIMIENTO[\s:]*([0-9]{2}/[0-9]{2}/[0-9]{4})', caseSensitive: false);
    
    final addressMatch = addressPattern.firstMatch(text);
    final birthDateMatch = birthDatePattern.firstMatch(text);
    
    return INEData(
      address: addressMatch?.group(1)?.trim(),
      birthDate: birthDateMatch?.group(1)?.trim(),
      isFront: false,
    );
  }

  /// Extraer datos de pasaporte
  PassportData _extractPassportData(String text) {
    // Patrones para datos de pasaporte (MRZ)
    final mrzPattern = RegExp(r'P<[A-Z]{3}([A-Z<]+)<<([A-Z<]+)<*([A-Z0-9<]{9})([0-9])[A-Z]{3}([0-9]{6})([0-9])([MF])([0-9]{6})([0-9])');
    
    final mrzMatch = mrzPattern.firstMatch(text.replaceAll(RegExp(r'\s'), ''));
    
    if (mrzMatch != null) {
      return PassportData(
        surname: mrzMatch.group(1)?.replaceAll('<', ' ').trim(),
        givenNames: mrzMatch.group(2)?.replaceAll('<', ' ').trim(),
        passportNumber: mrzMatch.group(3)?.replaceAll('<', ''),
        nationality: mrzMatch.group(4),
        birthDate: mrzMatch.group(5),
        sex: mrzMatch.group(7),
        expiryDate: mrzMatch.group(8),
      );
    }
    
    return const PassportData();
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

/// Modos de OCR
enum OCRMode {
  fast('Rápido'),
  accurate('Preciso'),
  balanced('Balanceado');

  const OCRMode(this.displayName);
  final String displayName;
}

/// Resultado de OCR
class OCRResult {
  final String text;
  final String originalText;
  final double confidence;
  final List<OCRWord> words;
  final List<OCRBlock> blocks;
  final Duration processingTime;
  final DocumentType documentType;

  const OCRResult({
    required this.text,
    required this.originalText,
    required this.confidence,
    required this.words,
    required this.blocks,
    required this.processingTime,
    required this.documentType,
  });

  bool get isHighConfidence => confidence > 0.8;
  bool get isMediumConfidence => confidence > 0.6;
  
  String get confidenceLevel {
    if (isHighConfidence) return 'Alta';
    if (isMediumConfidence) return 'Media';
    return 'Baja';
  }

  /// Convierte el resultado a un mapa para serialización
  Map<String, dynamic> toMap() {
    return {
      'text': text,
      'originalText': originalText,
      'confidence': confidence,
      'words': words.map((w) => w.toMap()).toList(),
      'blocks': blocks.map((b) => b.toMap()).toList(),
      'processingTime': processingTime.inMilliseconds,
      'documentType': documentType.name,
    };
  }
}

/// Palabra reconocida por OCR
class OCRWord {
  final String text;
  final double confidence;
  final OCRBoundingBox boundingBox;

  const OCRWord({
    required this.text,
    required this.confidence,
    required this.boundingBox,
  });

  /// Convierte la palabra a un mapa para serialización
  Map<String, dynamic> toMap() {
    return {
      'text': text,
      'confidence': confidence,
      'boundingBox': boundingBox.toMap(),
    };
  }
}

/// Bloque de texto reconocido por OCR
class OCRBlock {
  final String text;
  final double confidence;
  final OCRBoundingBox boundingBox;
  final List<OCRWord> words;

  const OCRBlock({
    required this.text,
    required this.confidence,
    required this.boundingBox,
    required this.words,
  });

  /// Convierte el bloque a un mapa para serialización
  Map<String, dynamic> toMap() {
    return {
      'text': text,
      'confidence': confidence,
      'boundingBox': boundingBox.toMap(),
      'words': words.map((w) => w.toMap()).toList(),
    };
  }
}

/// Bounding box para elementos de OCR
class OCRBoundingBox {
  final double x;
  final double y;
  final double width;
  final double height;

  const OCRBoundingBox({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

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

/// Datos extraídos de INE
class INEData {
  final String? name;
  final String? curp;
  final String? electorKey;
  final String? address;
  final String? birthDate;
  final bool isFront;

  const INEData({
    this.name,
    this.curp,
    this.electorKey,
    this.address,
    this.birthDate,
    this.isFront = true,
  });

  bool get isComplete {
    if (isFront) {
      return name != null && curp != null && electorKey != null;
    } else {
      return address != null && birthDate != null;
    }
  }

  /// Convierte los datos a un mapa para serialización
  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'curp': curp,
      'electorKey': electorKey,
      'address': address,
      'birthDate': birthDate,
      'isFront': isFront,
    };
  }
}

/// Datos extraídos de pasaporte
class PassportData {
  final String? surname;
  final String? givenNames;
  final String? passportNumber;
  final String? nationality;
  final String? birthDate;
  final String? sex;
  final String? expiryDate;

  const PassportData({
    this.surname,
    this.givenNames,
    this.passportNumber,
    this.nationality,
    this.birthDate,
    this.sex,
    this.expiryDate,
  });

  bool get isComplete {
    return surname != null &&
        givenNames != null &&
        passportNumber != null &&
        nationality != null;
  }

  /// Convierte los datos a un mapa para serialización
  Map<String, dynamic> toMap() {
    return {
      'surname': surname,
      'givenNames': givenNames,
      'passportNumber': passportNumber,
      'nationality': nationality,
      'birthDate': birthDate,
      'sex': sex,
      'expiryDate': expiryDate,
    };
  }
}

/// Excepción personalizada para errores de OCR
class OCRException implements Exception {
  final String code;
  final String message;

  const OCRException(this.code, this.message);

  @override
  String toString() => 'OCRException($code): $message';
}