import 'dart:async';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart' as camera;
import '../models/document_type.dart';
import '../models/capture_mode.dart';
import '../services/auth_service.dart';
import '../services/capture_pipeline_service.dart';
import '../services/database_service.dart';
import '../services/crypto_service.dart';
import '../services/keystore_service.dart';
import '../dao/encrypted_record_dao.dart';

// Importar tipos adicionales necesarios
export '../dao/encrypted_record_dao.dart' show DecryptedRecord, RecordStatistics;
export '../services/auth_service.dart' show AuthResult;
export '../services/capture_pipeline_service.dart' show CaptureSide, CaptureResult, ImageQuality;

/// Controlador principal de la aplicación
/// Maneja el estado global y la navegación entre pantallas
class AppController extends ChangeNotifier {
  static final AppController _instance = AppController._internal();
  factory AppController() => _instance;
  AppController._internal();

  // Servicios
  final AuthService _authService = AuthService();
  final CapturePipelineService _pipelineService = CapturePipelineService();
  late final KeystoreService _keystoreService;
  late final CryptoService _cryptoService;
  late final DatabaseService _databaseService;
  late final EncryptedRecordDao _recordDao;

  // Estado de la aplicación
  AppState _currentState = AppState.initializing;
  String? _currentSessionId;
  DocumentType _selectedDocumentType = DocumentType.ine;
  CaptureMode _selectedCaptureMode = CaptureMode.automatic;
  CaptureSide _currentSide = CaptureSide.front;
  
  // Cámaras disponibles
  List<camera.CameraDescription> _availableCameras = [];
  camera.CameraDescription? _selectedCamera;
  
  // Datos de sesión
  final Map<String, dynamic> _sessionMetadata = {};
  String? _lastError;
  bool _isProcessing = false;

  // Getters
  AppState get currentState => _currentState;
  String? get currentSessionId => _currentSessionId;
  DocumentType get selectedDocumentType => _selectedDocumentType;
  CaptureMode get selectedCaptureMode => _selectedCaptureMode;
  CaptureSide get currentSide => _currentSide;
  List<camera.CameraDescription> get availableCameras => _availableCameras;
  camera.CameraDescription? get selectedCamera => _selectedCamera;
  Map<String, dynamic> get sessionMetadata => Map.from(_sessionMetadata);
  String? get lastError => _lastError;
  bool get isProcessing => _isProcessing;
  bool _isAuthenticated = false;
  bool get isAuthenticated => _isAuthenticated;

  /// Inicializa la aplicación
  Future<void> initialize() async {
    try {
      _setState(AppState.initializing);
      
      // 1. Inicializar servicios base
      _keystoreService = KeystoreService();
       
      // Verificar si las claves RSA existen, si no, generarlas
      final keysExist = await _keystoreService.areKeysGenerated();
      if (!keysExist) {
        await _keystoreService.generateRSAKeyPair();
      }
       
      _cryptoService = CryptoService(_keystoreService);
       
      _databaseService = DatabaseService();
      await _databaseService.initialize();
       
      // 2. Inicializar cámaras
      _availableCameras = await camera.availableCameras();
      if (_availableCameras.isNotEmpty) {
        _selectedCamera = _availableCameras.first;
      }
      
      // 3. Inicializar servicios restantes
      final setupComplete = await _authService.isAuthSetupComplete();
      _isAuthenticated = setupComplete;
        
      await _pipelineService.initialize();
        
      _recordDao = EncryptedRecordDao(_databaseService, _cryptoService);
      
      // 4. Verificar autenticación
      if (_isAuthenticated) {
        _setState(AppState.ready);
      } else {
        _setState(AppState.needsAuth);
      }
      
    } catch (e) {
      _setError('Error inicializando aplicación: $e');
      _setState(AppState.error);
    }
  }

  /// Maneja la autenticación del usuario
  Future<bool> authenticate() async {
    try {
      _setProcessing(true);
      _clearError();
      
      final result = await _authService.authenticate();
      final success = result.isSuccess;
      
      if (success) {
        _setState(AppState.ready);
        return true;
      } else {
        _setError('Autenticación fallida');
        return false;
      }
    } catch (e) {
      _setError('Error en autenticación: $e');
      return false;
    } finally {
      _setProcessing(false);
    }
  }

  /// Cierra la sesión del usuario
  Future<void> logout() async {
    try {
      // Limpiar estado de autenticación
      _isAuthenticated = false;
      _cancelCurrentSession();
      _setState(AppState.needsAuth);
    } catch (e) {
      _setError('Error cerrando sesión: $e');
    }
  }

  /// Inicia una nueva sesión de captura
  Future<bool> startCaptureSession({
    required DocumentType documentType,
    required CaptureMode captureMode,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      _setProcessing(true);
      _clearError();
      
      // Cancelar sesión anterior si existe
      _cancelCurrentSession();
      
      // Configurar nueva sesión
      _selectedDocumentType = documentType;
      _selectedCaptureMode = captureMode;
      _currentSide = CaptureSide.front;
      _sessionMetadata.clear();
      if (metadata != null) {
        _sessionMetadata.addAll(metadata);
      }
      
      // Crear sesión en el pipeline
      _currentSessionId = await _pipelineService.startCaptureSession(
        documentType: documentType,
        captureMode: captureMode,
        metadata: _sessionMetadata,
      );
      
      _setState(AppState.capturing);
      return true;
      
    } catch (e) {
      _setError('Error iniciando captura: $e');
      return false;
    } finally {
      _setProcessing(false);
    }
  }

  /// Procesa una imagen capturada
  Future<CaptureResult?> processCapture({
    required camera.XFile imageFile,
    bool autoEnhance = true,
    bool correctPerspective = true,
  }) async {
    if (_currentSessionId == null) {
      _setError('No hay sesión activa');
      return null;
    }
    
    try {
      _setProcessing(true);
      _clearError();
      
      final result = await _pipelineService.processCapture(
        sessionId: _currentSessionId!,
        imageFile: imageFile,
        side: _currentSide,
        autoEnhance: autoEnhance,
        correctPerspective: correctPerspective,
      );
      
      // Verificar si la sesión está completa
      final session = _pipelineService.getSession(_currentSessionId!);
      if (session?.isComplete() == true) {
        _setState(AppState.completed);
      } else {
        // Cambiar al reverso si es necesario
        if (_currentSide == CaptureSide.front && 
            _selectedDocumentType.requiresBothSides) {
          _currentSide = CaptureSide.back;
        }
        _setState(AppState.previewing);
      }
      
      return result;
      
    } catch (e) {
      _setError('Error procesando captura: $e');
      return null;
    } finally {
      _setProcessing(false);
    }
  }

  /// Acepta la imagen actual y continúa
  void acceptCurrentCapture() {
    final session = _pipelineService.getSession(_currentSessionId!);
    if (session == null) return;
    
    if (session.isComplete()) {
      _setState(AppState.completed);
    } else {
      // Continuar con el siguiente lado
      _setState(AppState.capturing);
    }
  }

  /// Rechaza la imagen actual y vuelve a capturar
  void retakeCurrentCapture() {
    _setState(AppState.capturing);
  }

  /// Navega a la pantalla de revisión
  void goToReview() {
    if (_currentSessionId != null) {
      _setState(AppState.reviewing);
    }
  }

  /// Completa la sesión actual
  Future<bool> completeSession() async {
    if (_currentSessionId == null) return false;
    
    try {
      _setProcessing(true);
      
      // La sesión se completa automáticamente en el pipeline
      // cuando se procesan todas las imágenes necesarias
      
      _currentSessionId = null;
      _sessionMetadata.clear();
      _setState(AppState.ready);
      
      return true;
      
    } catch (e) {
      _setError('Error completando sesión: $e');
      return false;
    } finally {
      _setProcessing(false);
    }
  }

  /// Cancela la sesión actual
  void cancelCurrentSession() {
    _cancelCurrentSession();
    _setState(AppState.ready);
  }

  void _cancelCurrentSession() {
    if (_currentSessionId != null) {
      _pipelineService.cancelSession(_currentSessionId!);
      _currentSessionId = null;
      _sessionMetadata.clear();
    }
  }

  /// Cambia la cámara seleccionada
  void selectCamera(camera.CameraDescription camera) {
    _selectedCamera = camera;
    notifyListeners();
  }

  /// Obtiene registros guardados
  Future<List<DecryptedRecord>> getRecords({
    String? recordType,
    DateTime? startDate,
    DateTime? endDate,
    int? limit,
  }) async {
    try {
      return await _recordDao.getRecords(
        recordType: recordType,
        startDate: startDate,
        endDate: endDate,
        limit: limit,
      );
    } catch (e) {
      _setError('Error obteniendo registros: $e');
      return [];
    }
  }

  /// Obtiene un registro específico
  Future<DecryptedRecord?> getRecord(String id) async {
    try {
      return await _recordDao.getRecord(id);
    } catch (e) {
      _setError('Error obteniendo registro: $e');
      return null;
    }
  }

  /// Elimina un registro
  Future<bool> deleteRecord(String id) async {
    try {
      await _recordDao.deleteRecord(id);
      return true;
    } catch (e) {
      _setError('Error eliminando registro: $e');
      return false;
    }
  }

  /// Busca registros
  Future<List<DecryptedRecord>> searchRecords(String query) async {
    try {
      return await _recordDao.searchRecords(query);
    } catch (e) {
      _setError('Error buscando registros: $e');
      return [];
    }
  }

  /// Obtiene estadísticas
  Future<RecordStatistics?> getStatistics() async {
    try {
      return await _recordDao.getStatistics();
    } catch (e) {
      _setError('Error obteniendo estadísticas: $e');
      return null;
    }
  }

  /// Limpia sesiones expiradas
  void cleanupExpiredSessions() {
    _pipelineService.cleanupExpiredSessions();
  }

  // Métodos privados de estado
  void _setState(AppState newState) {
    if (_currentState != newState) {
      _currentState = newState;
      notifyListeners();
    }
  }

  void _setError(String error) {
    _lastError = error;
    notifyListeners();
  }

  void _clearError() {
    _lastError = null;
    notifyListeners();
  }

  void _setProcessing(bool processing) {
    _isProcessing = processing;
    notifyListeners();
  }

  /// Libera recursos
  @override
  void dispose() {
    _cancelCurrentSession();
    _pipelineService.dispose();
    super.dispose();
  }
}

/// Estados de la aplicación
enum AppState {
  initializing,
  needsAuth,
  ready,
  capturing,
  previewing,
  reviewing,
  completed,
  error,
}

/// Extensión para obtener descripciones de estado
extension AppStateExtension on AppState {
  String get description {
    switch (this) {
      case AppState.initializing:
        return 'Inicializando aplicación...';
      case AppState.needsAuth:
        return 'Autenticación requerida';
      case AppState.ready:
        return 'Listo para capturar';
      case AppState.capturing:
        return 'Capturando imagen';
      case AppState.previewing:
        return 'Revisando captura';
      case AppState.reviewing:
        return 'Revisando documento';
      case AppState.completed:
        return 'Captura completada';
      case AppState.error:
        return 'Error en la aplicación';
    }
  }

  bool get canCapture {
    return this == AppState.ready || this == AppState.capturing;
  }

  bool get canNavigate {
    return this != AppState.initializing && this != AppState.error;
  }
}