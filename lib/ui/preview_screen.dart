import 'package:flutter/material.dart';
import 'dart:io';

import '../services/image_processing_service.dart';
import '../ui/review_screen.dart';
import '../models/document_type.dart';
import '../models/capture_mode.dart';

/// Pantalla de previsualización de imagen capturada
class PreviewScreen extends StatefulWidget {
  final String imagePath;
  final DocumentType documentType;
  final CaptureMode captureMode;
  final Map<String, dynamic>? metadata;
  final String? frontImagePath; // Para el reverso de documentos

  const PreviewScreen({
    super.key,
    required this.imagePath,
    required this.documentType,
    required this.captureMode,
    this.metadata,
    this.frontImagePath,
  });

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen>
    with TickerProviderStateMixin {
  late AnimationController _fadeController;
  late AnimationController _scaleController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  
  late ImageProcessingService _imageProcessingService;
  
  bool _isProcessing = false;
  String? _processedImagePath;
  String? _errorMessage;
  
  // Opciones de procesamiento
  bool _autoEnhance = true;
  bool _perspectiveCorrection = true;
  ProcessingOptions? _processingOptions;

  @override
  void initState() {
    super.initState();
    
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    
    _scaleController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );
    
    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeInOut,
    ));
    
    _scaleAnimation = Tween<double>(
      begin: 0.8,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _scaleController,
      curve: Curves.elasticOut,
    ));
    
    _imageProcessingService = ImageProcessingService();
    
    _startAnimations();
    _initializeProcessing();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _scaleController.dispose();
    super.dispose();
  }

  void _startAnimations() {
    _fadeController.forward();
    _scaleController.forward();
  }

  Future<void> _initializeProcessing() async {
    _processingOptions = ProcessingOptions.defaultFor(widget.documentType);
    
    if (_autoEnhance) {
      await _processImage();
    }
  }

  Future<void> _processImage() async {
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    try {
      final result = await _imageProcessingService.processImage(
        widget.imagePath,
        widget.documentType,
        options: _processingOptions,
      );
      
      setState(() {
        _processedImagePath = result.processedPath;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Error al procesar imagen: $e';
      });
    } finally {
      setState(() {
        _isProcessing = false;
      });
    }
  }

  void _retakePhoto() {
    Navigator.of(context).pop();
  }

  void _acceptPhoto() {
    final imagePath = _processedImagePath ?? widget.imagePath;
    
    if (_isBackSide) {
      // Si es el reverso, ir a review con ambas imágenes
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (context) => ReviewScreen(
            frontImagePath: widget.frontImagePath!,
            backImagePath: imagePath,
            documentType: widget.documentType.name,
            captureMetadata: widget.metadata,
          ),
        ),
      );
    } else if (_requiresBackSide) {
      // Si requiere reverso, regresar a cámara para capturar reverso
      Navigator.of(context).pop({
        'action': 'capture_back',
        'frontImagePath': imagePath,
      });
    } else {
      // Si solo requiere una imagen, ir directamente a review
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (context) => ReviewScreen(
            frontImagePath: imagePath,
            documentType: widget.documentType.name,
            captureMetadata: widget.metadata,
          ),
        ),
      );
    }
  }

  bool get _isBackSide => widget.frontImagePath != null;
  
  bool get _requiresBackSide {
    return widget.documentType == DocumentType.ine ||
           widget.documentType == DocumentType.license;
  }

  void _toggleProcessingOption(String option) {
    setState(() {
      switch (option) {
        case 'autoEnhance':
          _autoEnhance = !_autoEnhance;
          break;
        case 'perspectiveCorrection':
          _perspectiveCorrection = !_perspectiveCorrection;
          break;
      }
      
      _processingOptions = ProcessingOptions(
        resize: _processingOptions?.resize ?? true,
        maxSize: _processingOptions?.maxSize ?? 2048,
        perspectiveCorrection: _perspectiveCorrection,
        enhance: _autoEnhance,
        enhancementLevel: _processingOptions?.enhancementLevel ?? EnhancementLevel.medium,
        sharpen: _processingOptions?.sharpen ?? false,
        enhanceText: _processingOptions?.enhanceText ?? true,
        denoiseLevel: _processingOptions?.denoiseLevel ?? 0,
        outputFormat: _processingOptions?.outputFormat ?? ImageFormat.jpeg,
      );
    });
    
    if (_autoEnhance || _perspectiveCorrection) {
      _processImage();
    } else {
      setState(() {
        _processedImagePath = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: _retakePhoto,
        ),
        title: Text(
          _isBackSide ? 'Reverso - ${widget.documentType.displayName}' : 'Frente - ${widget.documentType.displayName}',
          style: const TextStyle(color: Colors.white),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: Colors.white),
            onPressed: _showProcessingOptions,
          ),
        ],
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: Column(
            children: [
              Expanded(
                child: _buildImagePreview(),
              ),
              _buildBottomControls(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImagePreview() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.all(16),
      child: Stack(
        children: [
          // Imagen principal
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                File(_processedImagePath ?? widget.imagePath),
                fit: BoxFit.contain,
              ),
            ),
          ),
          
          // Overlay de procesamiento
          if (_isProcessing)
            Container(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                    SizedBox(height: 16),
                    Text(
                      'Procesando imagen...',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          
          // Indicador de mejoras aplicadas
          if (_processedImagePath != null && !_isProcessing)
            Positioned(
              top: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_fix_high, color: Colors.white, size: 16),
                    SizedBox(width: 4),
                    Text(
                      'Mejorada',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          
          // Mensaje de error
          if (_errorMessage != null)
            Positioned(
              bottom: 16,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error, color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBottomControls() {
    return Container(
      padding: const EdgeInsets.all(24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          // Botón de rehacer
          _buildControlButton(
            icon: Icons.refresh,
            label: 'Rehacer',
            onPressed: _retakePhoto,
            backgroundColor: Colors.grey[800]!,
          ),
          
          // Botón de aceptar
          _buildControlButton(
            icon: _isBackSide 
                ? Icons.check_circle 
                : _requiresBackSide 
                    ? Icons.flip_to_back 
                    : Icons.check_circle,
            label: _isBackSide 
                ? 'Finalizar' 
                : _requiresBackSide 
                    ? 'Reverso' 
                    : 'Aceptar',
            onPressed: _acceptPhoto,
            backgroundColor: Theme.of(context).primaryColor,
            isEnabled: !_isProcessing,
          ),
        ],
      ),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    required Color backgroundColor,
    bool isEnabled = true,
  }) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8),
        child: ElevatedButton(
          onPressed: isEnabled ? onPressed : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: backgroundColor,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            elevation: 4,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 28),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showProcessingOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Opciones de Procesamiento',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            
            SwitchListTile(
              title: const Text('Mejora Automática'),
              subtitle: const Text('Ajusta brillo, contraste y nitidez'),
              value: _autoEnhance,
              onChanged: (value) {
                _toggleProcessingOption('autoEnhance');
                Navigator.of(context).pop();
              },
            ),
            
            SwitchListTile(
              title: const Text('Corrección de Perspectiva'),
              subtitle: const Text('Endereza automáticamente el documento'),
              value: _perspectiveCorrection,
              onChanged: (value) {
                _toggleProcessingOption('perspectiveCorrection');
                Navigator.of(context).pop();
              },
            ),
            
            const SizedBox(height: 16),
            
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      _processImage();
                    },
                    child: const Text('Aplicar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}