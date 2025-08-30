import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:camera/camera.dart';

import '../services/camera_service.dart';
import '../models/document_type.dart';
import '../models/capture_mode.dart';

/// Cubit para manejar el estado de la cámara
class CameraCubit extends Cubit<CameraState> {
  final CameraService _cameraService;

  CameraCubit(this._cameraService) : super(CameraInitial());

  /// Inicializar cámara
  Future<void> initializeCamera() async {
    try {
      emit(CameraLoading());
      
      await _cameraService.initialize();
      final controller = await _cameraService.initializeController();
      
      emit(CameraReady(
        controller: controller,
        isFlashOn: _cameraService.currentFlashMode != FlashMode.off,
        documentType: DocumentType.ine,
        captureMode: CaptureMode.automatic,
        isCapturing: false,
      ));
    } catch (e) {
      emit(CameraError('Error al inicializar cámara: ${e.toString()}'));
    }
  }

  /// Alternar flash
  Future<void> toggleFlash() async {
    final currentState = state;
    if (currentState is CameraReady) {
      try {
        await _cameraService.toggleFlash();
        emit(currentState.copyWith(
          isFlashOn: _cameraService.currentFlashMode != FlashMode.off,
        ));
      } catch (e) {
        emit(CameraError('Error al cambiar flash: ${e.toString()}'));
      }
    }
  }

  /// Cambiar cámara
  Future<void> switchCamera() async {
    final currentState = state;
    if (currentState is CameraReady) {
      try {
        emit(currentState.copyWith(isCapturing: true));
        
        final controller = await _cameraService.switchCamera();
        
        emit(currentState.copyWith(
          controller: controller,
          isCapturing: false,
          isFlashOn: _cameraService.currentFlashMode != FlashMode.off,
        ));
      } catch (e) {
        emit(CameraError('Error al cambiar cámara: ${e.toString()}'));
      }
    }
  }

  /// Capturar imagen
  Future<void> captureImage() async {
    final currentState = state;
    if (currentState is CameraReady && !currentState.isCapturing) {
      try {
        emit(currentState.copyWith(isCapturing: true));
        
        final result = await _cameraService.captureImage(
          documentType: currentState.documentType,
          captureMode: currentState.captureMode,
        );
        
        emit(CameraCaptured(
          recordId: result.recordId,
          imagePath: result.tempImagePath,
          metadata: result.metadata,
          originalSize: result.originalSize,
          processedSize: result.processedSize,
        ));
        
        // Volver al estado ready después de un breve delay
        await Future.delayed(const Duration(milliseconds: 500));
        emit(currentState.copyWith(isCapturing: false));
      } catch (e) {
        emit(CameraError('Error al capturar imagen: ${e.toString()}'));
        // Volver al estado anterior en caso de error
        emit(currentState.copyWith(isCapturing: false));
      }
    }
  }

  /// Establecer tipo de documento
  void setDocumentType(DocumentType type) {
    final currentState = state;
    if (currentState is CameraReady) {
      emit(currentState.copyWith(documentType: type));
    }
  }

  /// Establecer modo de captura
  void setCaptureMode(CaptureMode mode) {
    final currentState = state;
    if (currentState is CameraReady) {
      emit(currentState.copyWith(captureMode: mode));
    }
  }

  /// Pausar cámara
  Future<void> pauseCamera() async {
    final currentState = state;
    if (currentState is CameraReady) {
      try {
        await currentState.controller.pausePreview();
        emit(CameraPaused());
      } catch (e) {
        // Ignorar errores de pausa
      }
    }
  }

  /// Reanudar cámara
  Future<void> resumeCamera() async {
    final currentState = state;
    if (currentState is CameraPaused) {
      try {
        emit(CameraLoading());
        await initializeCamera();
      } catch (e) {
        emit(CameraError('Error al reanudar cámara: ${e.toString()}'));
      }
    }
  }

  /// Limpiar error y reintentar
  Future<void> retry() async {
    await initializeCamera();
  }

  @override
  Future<void> close() async {
    await _cameraService.dispose();
    return super.close();
  }
}

/// Estados de la cámara
abstract class CameraState extends Equatable {
  const CameraState();

  @override
  List<Object?> get props => [];
}

/// Estado inicial
class CameraInitial extends CameraState {}

/// Estado de carga
class CameraLoading extends CameraState {}

/// Estado de cámara lista
class CameraReady extends CameraState {
  final CameraController controller;
  final bool isFlashOn;
  final DocumentType documentType;
  final CaptureMode captureMode;
  final bool isCapturing;

  const CameraReady({
    required this.controller,
    required this.isFlashOn,
    required this.documentType,
    required this.captureMode,
    required this.isCapturing,
  });

  CameraReady copyWith({
    CameraController? controller,
    bool? isFlashOn,
    DocumentType? documentType,
    CaptureMode? captureMode,
    bool? isCapturing,
  }) {
    return CameraReady(
      controller: controller ?? this.controller,
      isFlashOn: isFlashOn ?? this.isFlashOn,
      documentType: documentType ?? this.documentType,
      captureMode: captureMode ?? this.captureMode,
      isCapturing: isCapturing ?? this.isCapturing,
    );
  }

  @override
  List<Object?> get props => [
        controller,
        isFlashOn,
        documentType,
        captureMode,
        isCapturing,
      ];
}

/// Estado de cámara pausada
class CameraPaused extends CameraState {}

/// Estado de imagen capturada
class CameraCaptured extends CameraState {
  final String recordId;
  final String imagePath;
  final Map<String, dynamic> metadata;
  final int originalSize;
  final int processedSize;

  const CameraCaptured({
    required this.recordId,
    required this.imagePath,
    required this.metadata,
    required this.originalSize,
    required this.processedSize,
  });

  double get compressionRatio {
    return originalSize > 0 ? processedSize / originalSize : 0;
  }

  @override
  List<Object?> get props => [
        recordId,
        imagePath,
        metadata,
        originalSize,
        processedSize,
      ];
}

/// Estado de error
class CameraError extends CameraState {
  final String message;

  const CameraError(this.message);

  @override
  List<Object?> get props => [message];
}