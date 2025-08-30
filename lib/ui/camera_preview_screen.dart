import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/document_type.dart';
import '../models/capture_mode.dart';
import '../state/auth_cubit.dart';
import '../state/camera_cubit.dart';

/// Pantalla principal de previsualización de cámara
class CameraPreviewScreen extends StatefulWidget {
  final DocumentType documentType;
  final CaptureMode captureMode;

  const CameraPreviewScreen({
    super.key,
    required this.documentType,
    required this.captureMode,
  });

  @override
  State<CameraPreviewScreen> createState() => _CameraPreviewScreenState();
}

class _CameraPreviewScreenState extends State<CameraPreviewScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  late AnimationController _overlayAnimationController;
  late AnimationController _captureAnimationController;
  late Animation<double> _overlayOpacity;
  late Animation<double> _captureScale;

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _isInitialized = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    
    _overlayAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    
    _captureAnimationController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );
    
    _overlayOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _overlayAnimationController,
      curve: Curves.easeInOut,
    ));
    
    _captureScale = Tween<double>(
      begin: 1.0,
      end: 0.95,
    ).animate(CurvedAnimation(
      parent: _captureAnimationController,
      curve: Curves.easeInOut,
    ));

    _initializeCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _overlayAnimationController.dispose();
    _captureAnimationController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final cameraCubit = context.read<CameraCubit>();
    
    switch (state) {
      case AppLifecycleState.paused:
        cameraCubit.pauseCamera();
        break;
      case AppLifecycleState.resumed:
        if (_isInitialized) {
          cameraCubit.resumeCamera();
        }
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        break;
    }
  }

  Future<void> _initializeCamera() async {
    try {
      // Verificar permisos de cámara
      final cameraStatus = await Permission.camera.status;
      if (!cameraStatus.isGranted) {
        final result = await Permission.camera.request();
        if (!result.isGranted) {
          setState(() {
            _errorMessage = 'Se requiere permiso de cámara para usar la aplicación';
          });
          return;
        }
      }

      // Inicializar cámara
      final cameraCubit = context.read<CameraCubit>();
      await cameraCubit.initializeCamera();
      
      setState(() {
        _isInitialized = true;
      });
      
      _overlayAnimationController.forward();
    } catch (e) {
      setState(() {
        _errorMessage = 'Error al inicializar la cámara: ${e.toString()}';
      });
    }
  }

  void _onCapturePressed() {
    _captureAnimationController.forward().then((_) {
      _captureAnimationController.reverse();
    });
    
    final cameraCubit = context.read<CameraCubit>();
    cameraCubit.captureImage();
  }

  void _onFlashToggle() {
    final cameraCubit = context.read<CameraCubit>();
    cameraCubit.toggleFlash();
  }

  void _onCameraSwitch() {
    final cameraCubit = context.read<CameraCubit>();
    cameraCubit.switchCamera();
  }

  void _onSettingsPressed() {
    _scaffoldKey.currentState?.openEndDrawer();
  }

  void _onLogout() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cerrar Sesión'),
        content: const Text('¿Estás seguro de que quieres cerrar sesión?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              context.read<AuthCubit>().logout();
            },
            child: const Text('Cerrar Sesión'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_errorMessage != null) {
      return _ErrorView(
        message: _errorMessage!,
        onRetry: _initializeCamera,
        onLogout: _onLogout,
      );
    }

    if (!_isInitialized) {
      return const _LoadingView();
    }

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Colors.black,
      body: BlocConsumer<CameraCubit, CameraState>(
        listener: (context, state) {
          if (state is CameraError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.message),
                backgroundColor: Colors.red,
                duration: const Duration(seconds: 3),
              ),
            );
          } else if (state is CameraCaptured) {
            // Navegar a la pantalla de revisión
            Navigator.of(context).pushNamed(
              '/review',
              arguments: {
                'imagePath': state.imagePath,
                'metadata': state.metadata,
              },
            );
          }
        },
        builder: (context, state) {
          if (state is CameraLoading) {
            return const _LoadingView();
          }

          if (state is CameraReady) {
            return AnimatedBuilder(
              animation: _captureScale,
              builder: (context, child) {
                return Transform.scale(
                  scale: _captureScale.value,
                  child: Stack(
                    children: [
                      // Vista previa de la cámara
                      Positioned.fill(
                        child: CameraPreview(state.controller),
                      ),

                      // Overlay de la cámara
                      AnimatedBuilder(
                        animation: _overlayOpacity,
                        builder: (context, child) {
                          return Opacity(
                            opacity: _overlayOpacity.value,
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      IconButton(
                                        icon: Icon(
                                          state.isFlashOn ? Icons.flash_on : Icons.flash_off,
                                          color: Colors.white,
                                        ),
                                        onPressed: _onFlashToggle,
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.flip_camera_ios, color: Colors.white),
                                        onPressed: _onCameraSwitch,
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.settings, color: Colors.white),
                                        onPressed: _onSettingsPressed,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),

                      // Controles de captura
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: AnimatedBuilder(
                          animation: _overlayOpacity,
                          builder: (context, child) {
                            return Opacity(
                              opacity: _overlayOpacity.value,
                              child: Container(
                                padding: const EdgeInsets.all(20),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    FloatingActionButton(
                                      onPressed: state.isCapturing ? null : _onCapturePressed,
                                      backgroundColor: state.isCapturing ? Colors.grey : Colors.white,
                                      child: Icon(
                                        state.isCapturing ? Icons.hourglass_empty : Icons.camera_alt,
                                        color: Colors.black,
                                        size: 32,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),

                      // Indicador de captura
                      if (state.isCapturing)
                        Container(
                          color: Colors.white.withValues(alpha: 0.3),
                          child: const Center(
                            child: CircularProgressIndicator(
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          }

          return const _LoadingView();
        },
      ),
      endDrawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const DrawerHeader(
              decoration: BoxDecoration(
                color: Colors.blue,
              ),
              child: Text(
                'Configuración',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Cerrar Sesión'),
              onTap: _onLogout,
            ),
          ],
        ),
      ),
    );
  }
}

/// Vista de carga
class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      child: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
            SizedBox(height: 24),
            Text(
              'Inicializando cámara...',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Vista de error
class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onLogout;

  const _ErrorView({
    required this.message,
    required this.onRetry,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline,
                size: 80,
                color: Colors.red,
              ),
              const SizedBox(height: 24),
              const Text(
                'Error de Cámara',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ElevatedButton(
                    onPressed: onRetry,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                    ),
                    child: const Text('Reintentar'),
                  ),
                  ElevatedButton(
                    onPressed: onLogout,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                    ),
                    child: const Text('Cerrar Sesión'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}