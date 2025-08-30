import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import '../models/document_type.dart';
import '../models/capture_mode.dart';

/// Widget de overlay para la cámara con guías de captura
class CameraOverlay extends StatelessWidget {
  final CameraController? cameraController;
  final DocumentType documentType;
  final CaptureMode captureMode;
  final VoidCallback? onCapture;
  final VoidCallback? onSwitchCamera;
  final VoidCallback? onFlashToggle;
  final bool isFlashOn;
  final bool isCapturing;
  final double? documentDetectionConfidence;
  final Rect? detectedDocumentBounds;

  const CameraOverlay({
    Key? key,
    this.cameraController,
    required this.documentType,
    required this.captureMode,
    this.onCapture,
    this.onSwitchCamera,
    this.onFlashToggle,
    this.isFlashOn = false,
    this.isCapturing = false,
    this.documentDetectionConfidence,
    this.detectedDocumentBounds,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Overlay de guías de captura
        _buildCaptureGuides(context),
        
        // Indicadores de detección de documento
        if (detectedDocumentBounds != null)
          _buildDocumentDetectionOverlay(context),
        
        // Controles de cámara
        _buildCameraControls(context),
        
        // Información del documento
        _buildDocumentInfo(context),
        
        // Indicador de captura
        if (isCapturing)
          _buildCapturingIndicator(context),
      ],
    );
  }

  Widget _buildCaptureGuides(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final guideWidth = size.width * 0.8;
    final guideHeight = guideWidth * 0.63; // Proporción típica de documentos

    return Positioned.fill(
      child: CustomPaint(
        painter: CaptureGuidesPainter(
          captureMode: captureMode,
          documentType: documentType,
          guideWidth: guideWidth,
          guideHeight: guideHeight,
          confidence: documentDetectionConfidence ?? 0.0,
        ),
      ),
    );
  }

  Widget _buildDocumentDetectionOverlay(BuildContext context) {
    return Positioned.fill(
      child: CustomPaint(
        painter: DocumentDetectionPainter(
          bounds: detectedDocumentBounds!,
          confidence: documentDetectionConfidence ?? 0.0,
        ),
      ),
    );
  }

  Widget _buildCameraControls(BuildContext context) {
    return Positioned(
      bottom: 50,
      left: 0,
      right: 0,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          // Botón de flash
          _buildControlButton(
            icon: isFlashOn ? Icons.flash_on : Icons.flash_off,
            onPressed: onFlashToggle,
            tooltip: isFlashOn ? 'Desactivar flash' : 'Activar flash',
          ),
          
          // Botón de captura (solo en modo manual)
          if (captureMode == CaptureMode.manual)
            _buildCaptureButton(),
          
          // Botón de cambiar cámara
          _buildControlButton(
            icon: Icons.flip_camera_ios,
            onPressed: onSwitchCamera,
            tooltip: 'Cambiar cámara',
          ),
        ],
      ),
    );
  }

  Widget _buildCaptureButton() {
    return GestureDetector(
      onTap: isCapturing ? null : onCapture,
      child: Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isCapturing ? Colors.grey : Colors.white,
          border: Border.all(
            color: Colors.white,
            width: 4,
          ),
        ),
        child: isCapturing
            ? const CircularProgressIndicator(
                color: Colors.blue,
                strokeWidth: 3,
              )
            : const Icon(
                Icons.camera_alt,
                size: 40,
                color: Colors.black,
              ),
      ),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required VoidCallback? onPressed,
    required String tooltip,
  }) {
    return Tooltip(
      message: tooltip,
      child: Container(
        width: 50,
        height: 50,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black54,
        ),
        child: IconButton(
          icon: Icon(icon, color: Colors.white),
          onPressed: onPressed,
        ),
      ),
    );
  }

  Widget _buildDocumentInfo(BuildContext context) {
    return Positioned(
      top: 100,
      left: 20,
      right: 20,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Documento: ${documentType.displayName}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Modo: ${captureMode.displayName}',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 14,
              ),
            ),
            if (documentDetectionConfidence != null) ...[
              const SizedBox(height: 8),
              Text(
                'Detección: ${(documentDetectionConfidence! * 100).toInt()}%',
                style: TextStyle(
                  color: documentDetectionConfidence! > 0.8
                      ? Colors.green
                      : documentDetectionConfidence! > 0.5
                          ? Colors.orange
                          : Colors.red,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCapturingIndicator(BuildContext context) {
    return Positioned.fill(
      child: Container(
        color: Colors.black54,
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 4,
              ),
              SizedBox(height: 16),
              Text(
                'Capturando...',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Painter para las guías de captura
class CaptureGuidesPainter extends CustomPainter {
  final CaptureMode captureMode;
  final DocumentType documentType;
  final double guideWidth;
  final double guideHeight;
  final double confidence;

  CaptureGuidesPainter({
    required this.captureMode,
    required this.documentType,
    required this.guideWidth,
    required this.guideHeight,
    required this.confidence,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final centerX = size.width / 2;
    final centerY = size.height / 2;
    final left = centerX - guideWidth / 2;
    final top = centerY - guideHeight / 2;
    final right = centerX + guideWidth / 2;
    final bottom = centerY + guideHeight / 2;

    // Color basado en la confianza de detección
    Color guideColor;
    if (confidence > 0.8) {
      guideColor = Colors.green;
    } else if (confidence > 0.5) {
      guideColor = Colors.orange;
    } else {
      guideColor = Colors.white;
    }

    paint.color = guideColor;

    // Dibujar guías según el modo de captura
    switch (captureMode) {
      case CaptureMode.automatic:
        _drawAutomaticGuides(canvas, paint, left, top, right, bottom);
        break;
      case CaptureMode.manual:
        _drawManualGuides(canvas, paint, left, top, right, bottom);
        break;
      case CaptureMode.guided:
        _drawGuidedGuides(canvas, paint, left, top, right, bottom, size);
        break;
    }
  }

  void _drawAutomaticGuides(Canvas canvas, Paint paint, double left, double top, double right, double bottom) {
    // Rectángulo simple con esquinas redondeadas
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTRB(left, top, right, bottom),
      const Radius.circular(8),
    );
    canvas.drawRRect(rect, paint);
  }

  void _drawManualGuides(Canvas canvas, Paint paint, double left, double top, double right, double bottom) {
    // Esquinas en L
    const cornerLength = 30.0;
    
    // Esquina superior izquierda
    canvas.drawLine(Offset(left, top + cornerLength), Offset(left, top), paint);
    canvas.drawLine(Offset(left, top), Offset(left + cornerLength, top), paint);
    
    // Esquina superior derecha
    canvas.drawLine(Offset(right - cornerLength, top), Offset(right, top), paint);
    canvas.drawLine(Offset(right, top), Offset(right, top + cornerLength), paint);
    
    // Esquina inferior izquierda
    canvas.drawLine(Offset(left, bottom - cornerLength), Offset(left, bottom), paint);
    canvas.drawLine(Offset(left, bottom), Offset(left + cornerLength, bottom), paint);
    
    // Esquina inferior derecha
    canvas.drawLine(Offset(right - cornerLength, bottom), Offset(right, bottom), paint);
    canvas.drawLine(Offset(right, bottom), Offset(right, bottom - cornerLength), paint);
  }

  void _drawGuidedGuides(Canvas canvas, Paint paint, double left, double top, double right, double bottom, Size size) {
    // Combinar guías manuales con grid de alineación
    _drawManualGuides(canvas, paint, left, top, right, bottom);
    
    // Grid de alineación
    paint.color = paint.color.withValues(alpha: 0.3);
    paint.strokeWidth = 1;
    
    // Líneas verticales
    final thirdWidth = guideWidth / 3;
    canvas.drawLine(
      Offset(left + thirdWidth, top),
      Offset(left + thirdWidth, bottom),
      paint,
    );
    canvas.drawLine(
      Offset(left + 2 * thirdWidth, top),
      Offset(left + 2 * thirdWidth, bottom),
      paint,
    );
    
    // Líneas horizontales
    final thirdHeight = guideHeight / 3;
    canvas.drawLine(
      Offset(left, top + thirdHeight),
      Offset(right, top + thirdHeight),
      paint,
    );
    canvas.drawLine(
      Offset(left, top + 2 * thirdHeight),
      Offset(right, top + 2 * thirdHeight),
      paint,
    );
  }

  @override
  bool shouldRepaint(CaptureGuidesPainter oldDelegate) {
    return oldDelegate.confidence != confidence ||
           oldDelegate.captureMode != captureMode;
  }
}

/// Painter para la detección de documentos
class DocumentDetectionPainter extends CustomPainter {
  final Rect bounds;
  final double confidence;

  DocumentDetectionPainter({
    required this.bounds,
    required this.confidence,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    // Color basado en la confianza
    if (confidence > 0.8) {
      paint.color = Colors.green;
    } else if (confidence > 0.5) {
      paint.color = Colors.orange;
    } else {
      paint.color = Colors.red;
    }

    // Dibujar el rectángulo de detección
    canvas.drawRect(bounds, paint);
    
    // Dibujar esquinas destacadas
    paint.strokeWidth = 6;
    
    // Esquinas
    final corners = [
      bounds.topLeft,
      bounds.topRight,
      bounds.bottomLeft,
      bounds.bottomRight,
    ];
    
    for (final corner in corners) {
      canvas.drawCircle(corner, 4, paint..style = PaintingStyle.fill);
    }
  }

  @override
  bool shouldRepaint(DocumentDetectionPainter oldDelegate) {
    return oldDelegate.bounds != bounds || oldDelegate.confidence != confidence;
  }
}