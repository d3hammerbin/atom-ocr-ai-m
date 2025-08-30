import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';


import '../models/document_type.dart';

/// Servicio para procesamiento avanzado de imágenes
class ImageProcessingService {
  static const int _jpegQuality = 85;
  static const double _contrastFactor = 1.2;
  static const double _brightnessFactor = 10.0;

  /// Procesar imagen capturada según el tipo de documento
  Future<ProcessingResult> processImage(
    String inputPath,
    DocumentType documentType, {
    ProcessingOptions? options,
  }) async {
    try {
      final startTime = DateTime.now();
      
      // Cargar imagen original
      final originalImage = await _loadImage(inputPath);
      if (originalImage == null) {
        throw ImageProcessingException(
          'LOAD_ERROR',
          'No se pudo cargar la imagen: $inputPath',
        );
      }
      
      final processingOptions = options ?? ProcessingOptions.defaultFor(documentType);
      
      // Pipeline de procesamiento
      img.Image processedImage = originalImage;
      
      // 1. Redimensionar si es necesario
      if (processingOptions.resize) {
        processedImage = await _resizeImage(processedImage, processingOptions.maxSize);
      }
      
      // 2. Corrección de perspectiva
      if (processingOptions.perspectiveCorrection) {
        processedImage = await _correctPerspective(
          processedImage,
          documentType,
        );
      }
      
      // 3. Mejoras de imagen
      if (processingOptions.enhance) {
        processedImage = await _enhanceImage(
          processedImage,
          processingOptions.enhancementLevel,
        );
      }
      
      // 4. Filtros específicos del documento
      processedImage = await _applyDocumentFilters(
        processedImage,
        documentType,
        processingOptions,
      );
      
      // 5. Guardar imagen procesada
      final outputPath = await _saveProcessedImage(
        processedImage,
        inputPath,
        processingOptions.outputFormat,
      );
      
      final processingTime = DateTime.now().difference(startTime);
      
      return ProcessingResult(
        originalPath: inputPath,
        processedPath: outputPath,
        originalSize: _getImageSize(originalImage),
        processedSize: _getImageSize(processedImage),
        processingTime: processingTime,
        documentType: documentType,
        options: processingOptions,
      );
    } catch (e) {
      throw ImageProcessingException(
        'PROCESSING_ERROR',
        'Error al procesar imagen: $e',
      );
    }
  }

  /// Mejorar imagen para OCR
  Future<String> enhanceForOCR(
    String inputPath, {
    OCREnhancementLevel level = OCREnhancementLevel.balanced,
  }) async {
    try {
      final image = await _loadImage(inputPath);
      if (image == null) {
        throw const ImageProcessingException('LOAD_ERROR', 'No se pudo cargar imagen');
      }
      
      img.Image enhanced = image;
      
      switch (level) {
        case OCREnhancementLevel.light:
          enhanced = _applyLightEnhancement(enhanced);
          break;
        case OCREnhancementLevel.balanced:
          enhanced = _applyBalancedEnhancement(enhanced);
          break;
        case OCREnhancementLevel.aggressive:
          enhanced = _applyAggressiveEnhancement(enhanced);
          break;
      }
      
      return await _saveProcessedImage(
        enhanced,
        inputPath,
        ImageFormat.jpeg,
        suffix: '_ocr_enhanced',
      );
    } catch (e) {
      throw ImageProcessingException(
        'OCR_ENHANCEMENT_ERROR',
        'Error al mejorar imagen para OCR: $e',
      );
    }
  }

  /// Detectar bordes del documento
  Future<List<DocumentCorner>> detectDocumentEdges(
    String imagePath,
    DocumentType documentType,
  ) async {
    try {
      final image = await _loadImage(imagePath);
      if (image == null) return [];
      
      // Convertir a escala de grises
      final grayscale = img.grayscale(image);
      
      // Aplicar filtro Gaussian blur
      final blurred = img.gaussianBlur(grayscale, radius: 2);
      
      // Detectar bordes con Canny
      final edges = _cannyEdgeDetection(blurred);
      
      // Encontrar contornos
      final contours = _findContours(edges);
      
      // Filtrar y seleccionar el mejor contorno para el documento
      final documentContour = _selectDocumentContour(
        contours,
        documentType,
        image.width,
        image.height,
      );
      
      return documentContour;
    } catch (e) {
      throw ImageProcessingException(
        'EDGE_DETECTION_ERROR',
        'Error al detectar bordes: $e',
      );
    }
  }

  /// Crear thumbnail de imagen
  Future<String> createThumbnail(
    String inputPath, {
    int size = 200,
    ImageFormat format = ImageFormat.jpeg,
  }) async {
    try {
      final image = await _loadImage(inputPath);
      if (image == null) {
        throw const ImageProcessingException('LOAD_ERROR', 'No se pudo cargar imagen');
      }
      
      // Crear thumbnail manteniendo aspecto
      final thumbnail = img.copyResize(
        image,
        width: size,
        height: size,
        interpolation: img.Interpolation.cubic,
      );
      
      return await _saveProcessedImage(
        thumbnail,
        inputPath,
        format,
        suffix: '_thumb',
      );
    } catch (e) {
      throw ImageProcessingException(
        'THUMBNAIL_ERROR',
        'Error al crear thumbnail: $e',
      );
    }
  }

  /// Aplicar marca de agua
  Future<String> applyWatermark(
    String inputPath,
    String watermarkText, {
    WatermarkPosition position = WatermarkPosition.bottomRight,
    double opacity = 0.3,
  }) async {
    try {
      final image = await _loadImage(inputPath);
      if (image == null) {
        throw const ImageProcessingException('LOAD_ERROR', 'No se pudo cargar imagen');
      }
      
      final watermarked = _addTextWatermark(
        image,
        watermarkText,
        position,
        opacity,
      );
      
      return await _saveProcessedImage(
        watermarked,
        inputPath,
        ImageFormat.jpeg,
        suffix: '_watermarked',
      );
    } catch (e) {
      throw ImageProcessingException(
        'WATERMARK_ERROR',
        'Error al aplicar marca de agua: $e',
      );
    }
  }

  /// Cargar imagen desde archivo
  Future<img.Image?> _loadImage(String imagePath) async {
    try {
      final file = File(imagePath);
      if (!await file.exists()) return null;
      
      final bytes = await file.readAsBytes();
      return img.decodeImage(bytes);
    } catch (e) {
      return null;
    }
  }

  /// Redimensionar imagen manteniendo aspecto
  Future<img.Image> _resizeImage(img.Image image, int maxSize) async {
    final width = image.width;
    final height = image.height;
    
    if (width <= maxSize && height <= maxSize) {
      return image;
    }
    
    final aspectRatio = width / height;
    int newWidth, newHeight;
    
    if (width > height) {
      newWidth = maxSize;
      newHeight = (maxSize / aspectRatio).round();
    } else {
      newHeight = maxSize;
      newWidth = (maxSize * aspectRatio).round();
    }
    
    return img.copyResize(
      image,
      width: newWidth,
      height: newHeight,
      interpolation: img.Interpolation.cubic,
    );
  }

  /// Corregir perspectiva del documento
  Future<img.Image> _correctPerspective(
    img.Image image,
    DocumentType documentType,
  ) async {
    try {
      // Detectar esquinas del documento
      final corners = await detectDocumentEdges(
        '', // Se pasaría la imagen directamente en implementación real
        documentType,
      );
      
      if (corners.length != 4) {
        return image; // No se pudo detectar documento, retornar original
      }
      
      // Aplicar transformación de perspectiva
      return _applyPerspectiveTransform(image, corners, documentType);
    } catch (e) {
      return image; // En caso de error, retornar imagen original
    }
  }

  /// Aplicar transformación de perspectiva
  img.Image _applyPerspectiveTransform(
    img.Image image,
    List<DocumentCorner> corners,
    DocumentType documentType,
  ) {
    // Obtener dimensiones objetivo según el tipo de documento
    final targetSize = _getTargetDocumentSize(documentType);
    
    // Ordenar esquinas: top-left, top-right, bottom-right, bottom-left
    final sortedCorners = _sortCorners(corners);
    
    // Crear imagen rectificada
    final rectified = img.Image(
      width: targetSize.width,
      height: targetSize.height,
    );
    
    // Aplicar transformación bilineal
    for (int y = 0; y < targetSize.height; y++) {
      for (int x = 0; x < targetSize.width; x++) {
        final sourcePoint = _mapToSourceCoordinates(
          x,
          y,
          targetSize,
          sortedCorners,
        );
        
        if (_isValidCoordinate(sourcePoint, image)) {
          final pixel = image.getPixel(sourcePoint.x.round(), sourcePoint.y.round());
          rectified.setPixel(x, y, pixel);
        }
      }
    }
    
    return rectified;
  }

  /// Mejorar imagen con filtros
  Future<img.Image> _enhanceImage(
    img.Image image,
    EnhancementLevel level,
  ) async {
    img.Image enhanced = image;
    
    switch (level) {
      case EnhancementLevel.light:
        enhanced = img.adjustColor(
          enhanced,
          contrast: 1.1,
          brightness: 5,
        );
        break;
      case EnhancementLevel.medium:
        enhanced = img.adjustColor(
          enhanced,
          contrast: _contrastFactor,
          brightness: _brightnessFactor,
          saturation: 1.1,
        );
        enhanced = img.smooth(enhanced, weight: 0.5);
        break;
      case EnhancementLevel.high:
        enhanced = img.adjustColor(
          enhanced,
          contrast: 1.3,
          brightness: 15,
          saturation: 1.2,
        );
        enhanced = img.smooth(enhanced, weight: 1.0);
        enhanced = img.emboss(enhanced);
        break;
    }
    
    return enhanced;
  }

  /// Aplicar filtros específicos del documento
  Future<img.Image> _applyDocumentFilters(
    img.Image image,
    DocumentType documentType,
    ProcessingOptions options,
  ) async {
    img.Image filtered = image;
    
    switch (documentType) {
      case DocumentType.ine:
        // Filtros específicos para INE
        if (options.sharpen) {
          filtered = img.convolution(filtered, filter: [
            0, -1, 0,
            -1, 5, -1,
            0, -1, 0
          ]);
        }
        if (options.denoiseLevel > 0) {
          filtered = img.gaussianBlur(filtered, radius: options.denoiseLevel);
        }
        break;
        
      case DocumentType.passport:
        // Filtros para pasaporte (MRZ)
        filtered = img.grayscale(filtered);
        filtered = img.adjustColor(filtered, contrast: 1.4);
        break;
        
      case DocumentType.license:
        // Filtros para licencia
        if (options.enhanceText) {
          filtered = _enhanceTextRegions(filtered);
        }
        break;
        
      default:
        break;
    }
    
    return filtered;
  }

  /// Mejorar regiones de texto
  img.Image _enhanceTextRegions(img.Image image) {
    // Aplicar filtro para mejorar legibilidad del texto
    final enhanced = img.adjustColor(
      image,
      contrast: 1.3,
      brightness: 10,
    );
    
    return img.smooth(enhanced, weight: 0.3);
  }

  /// Aplicar mejoras ligeras para OCR
  img.Image _applyLightEnhancement(img.Image image) {
    return img.adjustColor(
      image,
      contrast: 1.1,
      brightness: 5,
    );
  }

  /// Aplicar mejoras balanceadas para OCR
  img.Image _applyBalancedEnhancement(img.Image image) {
    img.Image enhanced = img.adjustColor(
      image,
      contrast: 1.2,
      brightness: 10,
    );
    
    enhanced = img.smooth(enhanced, weight: 0.5);
    return enhanced;
  }

  /// Aplicar mejoras agresivas para OCR
  img.Image _applyAggressiveEnhancement(img.Image image) {
    img.Image enhanced = img.grayscale(image);
    
    enhanced = img.adjustColor(
      enhanced,
      contrast: 1.5,
      brightness: 20,
    );
    
    enhanced = img.smooth(enhanced, weight: 1.0);
    
    // Aplicar threshold adaptativo
    enhanced = _adaptiveThreshold(enhanced);
    
    return enhanced;
  }

  /// Aplicar threshold adaptativo
  img.Image _adaptiveThreshold(img.Image image) {
    final threshold = img.Image.from(image);
    
    for (int y = 0; y < image.height; y++) {
      for (int x = 0; x < image.width; x++) {
        final pixel = image.getPixel(x, y);
        final gray = img.getLuminance(pixel);
        
        // Threshold simple (se podría mejorar con algoritmo adaptativo)
        final newPixel = gray > 128 ? img.ColorRgb8(255, 255, 255) : img.ColorRgb8(0, 0, 0);
        threshold.setPixel(x, y, newPixel);
      }
    }
    
    return threshold;
  }

  /// Detección de bordes Canny (implementación simplificada)
  img.Image _cannyEdgeDetection(img.Image image) {
    // Implementación simplificada de Canny
    // En una implementación real se usaría una librería especializada
    
    final edges = img.sobel(image);
    return edges;
  }

  /// Encontrar contornos en imagen de bordes
  List<List<DocumentCorner>> _findContours(img.Image edges) {
    // Implementación simplificada de detección de contornos
    // En una implementación real se usaría OpenCV o similar
    
    return [];
  }

  /// Seleccionar el mejor contorno para el documento
  List<DocumentCorner> _selectDocumentContour(
    List<List<DocumentCorner>> contours,
    DocumentType documentType,
    int imageWidth,
    int imageHeight,
  ) {
    // Implementación simplificada
    // Retornar esquinas por defecto si no se detecta documento
    
    return [
      const DocumentCorner(x: 0.1, y: 0.1),
      const DocumentCorner(x: 0.9, y: 0.1),
      const DocumentCorner(x: 0.9, y: 0.9),
      const DocumentCorner(x: 0.1, y: 0.9),
    ];
  }

  /// Añadir marca de agua de texto
  img.Image _addTextWatermark(
    img.Image image,
    String text,
    WatermarkPosition position,
    double opacity,
  ) {
    // Implementación simplificada de marca de agua
    // En una implementación real se usaría una librería de texto
    
    return image;
  }

  /// Guardar imagen procesada
  Future<String> _saveProcessedImage(
    img.Image image,
    String originalPath,
    ImageFormat format, {
    String suffix = '_processed',
  }) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final originalName = path.basenameWithoutExtension(originalPath);
      final extension = _getFormatExtension(format);
      
      final outputPath = path.join(
        tempDir.path,
        '$originalName$suffix.$extension',
      );
      
      Uint8List bytes;
      switch (format) {
        case ImageFormat.jpeg:
          bytes = Uint8List.fromList(img.encodeJpg(image, quality: _jpegQuality));
          break;
        case ImageFormat.png:
          bytes = Uint8List.fromList(img.encodePng(image));
          break;
        case ImageFormat.webp:
          bytes = Uint8List.fromList(img.encodeJpg(image, quality: _jpegQuality));
          break;
      }
      
      final outputFile = File(outputPath);
      await outputFile.writeAsBytes(bytes);
      
      return outputPath;
    } catch (e) {
      throw ImageProcessingException(
        'SAVE_ERROR',
        'Error al guardar imagen: $e',
      );
    }
  }

  /// Obtener tamaño de imagen
  ImageSize _getImageSize(img.Image image) {
    return ImageSize(width: image.width, height: image.height);
  }

  /// Obtener tamaño objetivo del documento
  ImageSize _getTargetDocumentSize(DocumentType documentType) {
    switch (documentType) {
      case DocumentType.ine:
        return const ImageSize(width: 856, height: 540); // Proporción INE
      case DocumentType.passport:
        return const ImageSize(width: 600, height: 400);
      case DocumentType.license:
        return const ImageSize(width: 800, height: 500);
      default:
        return const ImageSize(width: 800, height: 600);
    }
  }

  /// Ordenar esquinas del documento
  List<DocumentCorner> _sortCorners(List<DocumentCorner> corners) {
    // Implementación simplificada de ordenamiento de esquinas
    return corners;
  }

  /// Mapear coordenadas a imagen fuente
  DocumentCorner _mapToSourceCoordinates(
    int x,
    int y,
    ImageSize targetSize,
    List<DocumentCorner> corners,
  ) {
    // Implementación simplificada de mapeo de coordenadas
    return DocumentCorner(x: x.toDouble(), y: y.toDouble());
  }

  /// Verificar si las coordenadas son válidas
  bool _isValidCoordinate(DocumentCorner point, img.Image image) {
    return point.x >= 0 &&
        point.x < image.width &&
        point.y >= 0 &&
        point.y < image.height;
  }

  /// Obtener extensión del formato
  String _getFormatExtension(ImageFormat format) {
    switch (format) {
      case ImageFormat.jpeg:
        return 'jpg';
      case ImageFormat.png:
        return 'png';
      case ImageFormat.webp:
        return 'webp';
    }
  }
}

/// Opciones de procesamiento de imagen
class ProcessingOptions {
  final bool resize;
  final int maxSize;
  final bool perspectiveCorrection;
  final bool enhance;
  final EnhancementLevel enhancementLevel;
  final bool sharpen;
  final bool enhanceText;
  final int denoiseLevel;
  final ImageFormat outputFormat;

  const ProcessingOptions({
    this.resize = true,
    this.maxSize = 2048,
    this.perspectiveCorrection = true,
    this.enhance = true,
    this.enhancementLevel = EnhancementLevel.medium,
    this.sharpen = false,
    this.enhanceText = true,
    this.denoiseLevel = 0,
    this.outputFormat = ImageFormat.jpeg,
  });

  factory ProcessingOptions.defaultFor(DocumentType documentType) {
    switch (documentType) {
      case DocumentType.ine:
        return const ProcessingOptions(
          enhancementLevel: EnhancementLevel.medium,
          sharpen: true,
          enhanceText: true,
        );
      case DocumentType.passport:
        return const ProcessingOptions(
          enhancementLevel: EnhancementLevel.high,
          sharpen: true,
          enhanceText: true,
        );
      case DocumentType.license:
        return const ProcessingOptions(
          enhancementLevel: EnhancementLevel.medium,
          enhanceText: true,
        );
      default:
        return const ProcessingOptions();
    }
  }
}

/// Niveles de mejora de imagen
enum EnhancementLevel {
  light('Ligero'),
  medium('Medio'),
  high('Alto');

  const EnhancementLevel(this.displayName);
  final String displayName;
}

/// Niveles de mejora para OCR
enum OCREnhancementLevel {
  light('Ligero'),
  balanced('Balanceado'),
  aggressive('Agresivo');

  const OCREnhancementLevel(this.displayName);
  final String displayName;
}

/// Formatos de imagen
enum ImageFormat {
  jpeg('JPEG'),
  png('PNG'),
  webp('WebP');

  const ImageFormat(this.displayName);
  final String displayName;
}

/// Posiciones de marca de agua
enum WatermarkPosition {
  topLeft('Superior Izquierda'),
  topRight('Superior Derecha'),
  bottomLeft('Inferior Izquierda'),
  bottomRight('Inferior Derecha'),
  center('Centro');

  const WatermarkPosition(this.displayName);
  final String displayName;
}

/// Resultado del procesamiento
class ProcessingResult {
  final String originalPath;
  final String processedPath;
  final ImageSize originalSize;
  final ImageSize processedSize;
  final Duration processingTime;
  final DocumentType documentType;
  final ProcessingOptions options;

  const ProcessingResult({
    required this.originalPath,
    required this.processedPath,
    required this.originalSize,
    required this.processedSize,
    required this.processingTime,
    required this.documentType,
    required this.options,
  });

  double get compressionRatio {
    final originalPixels = originalSize.width * originalSize.height;
    final processedPixels = processedSize.width * processedSize.height;
    return processedPixels / originalPixels;
  }
}

/// Tamaño de imagen
class ImageSize {
  final int width;
  final int height;

  const ImageSize({required this.width, required this.height});

  double get aspectRatio => width / height;
  int get totalPixels => width * height;
}

/// Esquina del documento
class DocumentCorner {
  final double x;
  final double y;

  const DocumentCorner({required this.x, required this.y});
}

/// Excepción de procesamiento de imagen
class ImageProcessingException implements Exception {
  final String code;
  final String message;

  const ImageProcessingException(this.code, this.message);

  @override
  String toString() => 'ImageProcessingException($code): $message';
}