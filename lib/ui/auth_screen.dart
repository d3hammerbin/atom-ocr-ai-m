import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:local_auth/local_auth.dart';
import '../state/auth_cubit.dart';
import 'widgets/pin_input_widget.dart';
import 'widgets/biometric_setup_widget.dart';
import 'widgets/emulator_security_info_widget.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({Key? key}) : super(key: key);

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final PageController _pageController = PageController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BlocConsumer<AuthCubit, AuthState>(
        listener: (context, state) {
          if (state is AuthError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.message),
                backgroundColor: Colors.red,
                duration: const Duration(seconds: 3),
              ),
            );
          }
        },
        builder: (context, state) {
          if (state is AuthLoading) {
            return const _LoadingView();
          }

          if (state is AuthDeviceSecurityRequired) {
            return EmulatorSecurityInfoWidget(
              onContinue: () {
                context.read<AuthCubit>().checkAuthStatus();
              },
            );
          }

          if (state is AuthSetupRequired) {
            return _SetupView(
              biometricAvailable: state.biometricAvailable,
              availableBiometrics: state.availableBiometrics,
              onSetupComplete: (pin, enableBiometric) {
                context.read<AuthCubit>().setupAuthentication(
                      pin: pin,
                      enableBiometric: enableBiometric,
                    );
              },
            );
          }

          if (state is AuthUnauthenticated) {
            return _LoginView(
              canUseBiometric: state.canUseBiometric,
              allowPinFallback: state.allowPinFallback,
              message: state.message,
              onBiometricAuth: () {
                context.read<AuthCubit>().authenticateWithBiometric();
              },
              onPinAuth: (pin) {
                context.read<AuthCubit>().authenticateWithPin(pin);
              },
            );
          }

          return const _LoadingView();
        },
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
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1976D2), Color(0xFF42A5F5)],
        ),
      ),
      child: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
            SizedBox(height: 24),
            Text(
              'Atom OCR AI',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Inicializando sistema de seguridad...',
              style: TextStyle(
                fontSize: 16,
                color: Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Vista de configuración inicial
class _SetupView extends StatefulWidget {
  final bool biometricAvailable;
  final List<BiometricType> availableBiometrics;
  final Function(String pin, bool enableBiometric) onSetupComplete;

  const _SetupView({
    required this.biometricAvailable,
    required this.availableBiometrics,
    required this.onSetupComplete,
  });

  @override
  State<_SetupView> createState() => _SetupViewState();
}

class _SetupViewState extends State<_SetupView> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  String? _pin;
  bool _enableBiometric = false;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _nextPage() {
    if (_currentPage < 2) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _previousPage() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1976D2), Color(0xFF42A5F5)],
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  const Icon(
                    Icons.security,
                    size: 64,
                    color: Colors.white,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Configuración de Seguridad',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Configura tu método de autenticación',
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),

            // Progress indicator
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: LinearProgressIndicator(
                value: (_currentPage + 1) / 3,
                backgroundColor: Colors.white.withValues(alpha: 0.3),
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),

            // Content
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (page) {
                  setState(() {
                    _currentPage = page;
                  });
                },
                children: [
                  _WelcomePage(onNext: _nextPage),
                  _PinSetupPage(
                    onPinSet: (pin) {
                      _pin = pin;
                      _nextPage();
                    },
                    onBack: _previousPage,
                  ),
                  _BiometricSetupPage(
                    biometricAvailable: widget.biometricAvailable,
                    availableBiometrics: widget.availableBiometrics,
                    onSetupComplete: (enableBiometric) {
                      _enableBiometric = enableBiometric;
                      if (_pin != null) {
                        widget.onSetupComplete(_pin!, _enableBiometric);
                      }
                    },
                    onBack: _previousPage,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Vista de inicio de sesión
class _LoginView extends StatefulWidget {
  final bool canUseBiometric;
  final bool allowPinFallback;
  final String? message;
  final VoidCallback onBiometricAuth;
  final Function(String pin) onPinAuth;

  const _LoginView({
    required this.canUseBiometric,
    required this.allowPinFallback,
    this.message,
    required this.onBiometricAuth,
    required this.onPinAuth,
  });

  @override
  State<_LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<_LoginView> {
  bool _showPinInput = false;

  @override
  void initState() {
    super.initState();
    // Si no hay biometría disponible, mostrar PIN directamente
    if (!widget.canUseBiometric) {
      _showPinInput = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1976D2), Color(0xFF42A5F5)],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Logo y título
              const Icon(
                Icons.document_scanner,
                size: 80,
                color: Colors.white,
              ),
              const SizedBox(height: 24),
              const Text(
                'Atom OCR AI',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Scanner Seguro de Documentos',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 48),

              // Mensaje de error si existe
              if (widget.message != null) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.warning, color: Colors.white),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.message!,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // Contenido de autenticación
              if (!_showPinInput && widget.canUseBiometric) ...[
                // Botón de autenticación biométrica
                ElevatedButton.icon(
                  onPressed: widget.onBiometricAuth,
                  icon: const Icon(Icons.fingerprint, size: 32),
                  label: const Text(
                    'Autenticar con Biometría',
                    style: TextStyle(fontSize: 18),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF1976D2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 16,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Botón para usar PIN
                if (widget.allowPinFallback)
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _showPinInput = true;
                      });
                    },
                    child: const Text(
                      'Usar PIN en su lugar',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
              ] else ...[
                // Input de PIN
                PinInputWidget(
                  onPinComplete: widget.onPinAuth,
                  title: 'Ingresa tu PIN',
                  subtitle: 'Introduce tu PIN de 6 dígitos',
                ),
                const SizedBox(height: 24),

                // Botón para volver a biometría
                if (widget.canUseBiometric)
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        _showPinInput = false;
                      });
                    },
                    icon: const Icon(Icons.fingerprint, color: Colors.white),
                    label: const Text(
                      'Usar Biometría',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Página de bienvenida en la configuración
class _WelcomePage extends StatelessWidget {
  final VoidCallback onNext;

  const _WelcomePage({required this.onNext});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.shield_outlined,
            size: 120,
            color: Colors.white,
          ),
          const SizedBox(height: 32),
          const Text(
            '¡Bienvenido!',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Atom OCR AI utiliza cifrado de grado militar para proteger tus documentos. Configuremos tu método de autenticación.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              color: Colors.white.withValues(alpha: 0.9),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 48),
          ElevatedButton(
            onPressed: onNext,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF1976D2),
              padding: const EdgeInsets.symmetric(
                horizontal: 48,
                vertical: 16,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Comenzar',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

/// Página de configuración de PIN
class _PinSetupPage extends StatelessWidget {
  final Function(String pin) onPinSet;
  final VoidCallback onBack;

  const _PinSetupPage({
    required this.onPinSet,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        children: [
          const Spacer(),
          const Icon(
            Icons.pin_outlined,
            size: 80,
            color: Colors.white,
          ),
          const SizedBox(height: 24),
          PinInputWidget(
            onPinComplete: onPinSet,
            title: 'Crear PIN',
            subtitle: 'Crea un PIN de 6 dígitos para proteger tus documentos',
            isSetup: true,
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: onBack,
                child: const Text(
                  'Atrás',
                  style: TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
              const SizedBox(), // Spacer
            ],
          ),
        ],
      ),
    );
  }
}

/// Página de configuración biométrica
class _BiometricSetupPage extends StatelessWidget {
  final bool biometricAvailable;
  final List<BiometricType> availableBiometrics;
  final Function(bool enable) onSetupComplete;
  final VoidCallback onBack;

  const _BiometricSetupPage({
    required this.biometricAvailable,
    required this.availableBiometrics,
    required this.onSetupComplete,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        children: [
          const Spacer(),
          BiometricSetupWidget(
            biometricAvailable: biometricAvailable,
            availableBiometrics: availableBiometrics,
            onSetupComplete: onSetupComplete,
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: onBack,
                child: const Text(
                  'Atrás',
                  style: TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
              const SizedBox(), // Spacer
            ],
          ),
        ],
      ),
    );
  }
}