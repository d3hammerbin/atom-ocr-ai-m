import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:local_auth/local_auth.dart';

import '../services/auth_service.dart';

/// Estados de autenticación
abstract class AuthState extends Equatable {
  const AuthState();

  @override
  List<Object?> get props => [];
}

/// Estado inicial
class AuthInitial extends AuthState {
  const AuthInitial();
}

/// Estado de carga
class AuthLoading extends AuthState {
  const AuthLoading();
}

/// Usuario autenticado
class AuthAuthenticated extends AuthState {
  final DateTime authenticatedAt;
  final bool usedBiometric;

  const AuthAuthenticated({
    required this.authenticatedAt,
    required this.usedBiometric,
  });

  @override
  List<Object?> get props => [authenticatedAt, usedBiometric];
}

/// Usuario no autenticado
class AuthUnauthenticated extends AuthState {
  final String? message;
  final bool canUseBiometric;
  final bool allowPinFallback;

  const AuthUnauthenticated({
    this.message,
    this.canUseBiometric = false,
    this.allowPinFallback = false,
  });

  @override
  List<Object?> get props => [message, canUseBiometric, allowPinFallback];
}

/// Configuración inicial requerida
class AuthSetupRequired extends AuthState {
  final bool biometricAvailable;
  final List<BiometricType> availableBiometrics;

  const AuthSetupRequired({
    required this.biometricAvailable,
    required this.availableBiometrics,
  });

  @override
  List<Object?> get props => [biometricAvailable, availableBiometrics];
}

/// Seguridad del dispositivo no configurada
class AuthDeviceSecurityRequired extends AuthState {
  const AuthDeviceSecurityRequired();
}

/// Error de autenticación
class AuthError extends AuthState {
  final String message;
  final Exception? exception;

  const AuthError({
    required this.message,
    this.exception,
  });

  @override
  List<Object?> get props => [message, exception];
}

/// Cubit para manejar la autenticación
class AuthCubit extends Cubit<AuthState> {
  final AuthService _authService;

  AuthCubit(this._authService) : super(const AuthInitial());

  /// Verifica el estado de autenticación al iniciar
  Future<void> checkAuthStatus() async {
    try {
      emit(const AuthLoading());

      // Primero verificar si el dispositivo tiene seguridad configurada
      final isDeviceSecure = await _authService.isDeviceSecure();
      if (!isDeviceSecure) {
        emit(const AuthDeviceSecurityRequired());
        return;
      }

      final isSetupComplete = await _authService.isAuthSetupComplete();
      
      if (!isSetupComplete) {
        // Verificar disponibilidad biométrica para configuración inicial
        final biometricAvailable = await _authService.isBiometricAvailable();
        final availableBiometrics = await _authService.getAvailableBiometrics();
        
        emit(AuthSetupRequired(
          biometricAvailable: biometricAvailable,
          availableBiometrics: availableBiometrics,
        ));
        return;
      }

      // Si ya está configurado, mostrar pantalla de autenticación
      final biometricEnabled = await _authService.isBiometricEnabled();
      final biometricAvailable = await _authService.isBiometricAvailable();
      
      emit(AuthUnauthenticated(
        canUseBiometric: biometricEnabled && biometricAvailable,
        allowPinFallback: true,
      ));
    } catch (e) {
      emit(AuthError(
        message: 'Error verificando estado de autenticación',
        exception: e is Exception ? e : Exception(e.toString()),
      ));
    }
  }

  /// Configura la autenticación inicial
  Future<void> setupAuthentication({
    required String pin,
    required bool enableBiometric,
  }) async {
    try {
      emit(const AuthLoading());

      // Configurar PIN
      final pinSetup = await _authService.setupPin(pin);
      if (!pinSetup) {
        emit(const AuthError(message: 'Error configurando PIN'));
        return;
      }

      // Configurar biometría si está disponible y habilitada
      if (enableBiometric) {
        final biometricAvailable = await _authService.isBiometricAvailable();
        if (biometricAvailable) {
          await _authService.setBiometricEnabled(true);
        }
      }

      // Autenticar automáticamente después de la configuración
      emit(AuthAuthenticated(
        authenticatedAt: DateTime.now(),
        usedBiometric: false,
      ));
    } catch (e) {
      emit(AuthError(
        message: 'Error en configuración inicial',
        exception: e is Exception ? e : Exception(e.toString()),
      ));
    }
  }

  /// Autentica con biometría
  Future<void> authenticateWithBiometric() async {
    try {
      emit(const AuthLoading());

      final result = await _authService.authenticate();
      
      if (result.isSuccess) {
        emit(AuthAuthenticated(
          authenticatedAt: DateTime.now(),
          usedBiometric: true,
        ));
      } else if (result.allowsPinFallback) {
        emit(const AuthUnauthenticated(
          message: 'Autenticación biométrica fallida. Usa tu PIN.',
          canUseBiometric: true,
          allowPinFallback: true,
        ));
      } else {
        emit(AuthUnauthenticated(
          message: result.message,
          canUseBiometric: await _authService.isBiometricEnabled(),
          allowPinFallback: true,
        ));
      }
    } catch (e) {
      emit(AuthError(
        message: 'Error en autenticación biométrica',
        exception: e is Exception ? e : Exception(e.toString()),
      ));
    }
  }

  /// Autentica con PIN
  Future<void> authenticateWithPin(String pin) async {
    try {
      emit(const AuthLoading());

      final result = await _authService.authenticate(pin: pin);
      
      if (result.isSuccess) {
        emit(AuthAuthenticated(
          authenticatedAt: DateTime.now(),
          usedBiometric: false,
        ));
      } else {
        final biometricEnabled = await _authService.isBiometricEnabled();
        final biometricAvailable = await _authService.isBiometricAvailable();
        
        emit(AuthUnauthenticated(
          message: result.message,
          canUseBiometric: biometricEnabled && biometricAvailable,
          allowPinFallback: true,
        ));
      }
    } catch (e) {
      emit(AuthError(
        message: 'Error en autenticación con PIN',
        exception: e is Exception ? e : Exception(e.toString()),
      ));
    }
  }

  /// Cambia el PIN del usuario
  Future<void> changePin(String currentPin, String newPin) async {
    try {
      emit(const AuthLoading());

      final success = await _authService.changePin(currentPin, newPin);
      
      if (success) {
        // Mantener el estado autenticado después del cambio
        if (state is AuthAuthenticated) {
          final currentState = state as AuthAuthenticated;
          emit(AuthAuthenticated(
            authenticatedAt: currentState.authenticatedAt,
            usedBiometric: currentState.usedBiometric,
          ));
        }
      } else {
        emit(const AuthError(message: 'PIN actual incorrecto'));
      }
    } catch (e) {
      emit(AuthError(
        message: 'Error cambiando PIN',
        exception: e is Exception ? e : Exception(e.toString()),
      ));
    }
  }

  /// Habilita o deshabilita la autenticación biométrica
  Future<void> toggleBiometric(bool enable) async {
    try {
      if (enable) {
        final available = await _authService.isBiometricAvailable();
        if (!available) {
          emit(const AuthError(
            message: 'Autenticación biométrica no disponible en este dispositivo'
          ));
          return;
        }
      }

      final success = await _authService.setBiometricEnabled(enable);
      
      if (!success) {
        emit(const AuthError(
          message: 'Error configurando autenticación biométrica'
        ));
      }
      // El estado actual se mantiene, solo se actualiza la configuración
    } catch (e) {
      emit(AuthError(
        message: 'Error en configuración biométrica',
        exception: e is Exception ? e : Exception(e.toString()),
      ));
    }
  }

  /// Cierra sesión
  Future<void> logout() async {
    try {
      final biometricEnabled = await _authService.isBiometricEnabled();
      final biometricAvailable = await _authService.isBiometricAvailable();
      
      emit(AuthUnauthenticated(
        canUseBiometric: biometricEnabled && biometricAvailable,
        allowPinFallback: true,
      ));
    } catch (e) {
      emit(const AuthUnauthenticated(
        message: 'Error cerrando sesión',
        canUseBiometric: false,
        allowPinFallback: true,
      ));
    }
  }

  /// Resetea la autenticación (solo para desarrollo)
  Future<void> resetAuth() async {
    try {
      await _authService.resetAuth();
      emit(const AuthInitial());
    } catch (e) {
      emit(AuthError(
        message: 'Error reseteando autenticación',
        exception: e is Exception ? e : Exception(e.toString()),
      ));
    }
  }

  /// Verifica si la sesión sigue siendo válida
  bool isSessionValid() {
    if (state is! AuthAuthenticated) {
      return false;
    }
    
    final authState = state as AuthAuthenticated;
    final now = DateTime.now();
    final sessionDuration = now.difference(authState.authenticatedAt);
    
    // Sesión válida por 30 minutos
    return sessionDuration.inMinutes < 30;
  }

  /// Renueva la sesión si es necesaria
  Future<void> renewSessionIfNeeded() async {
    if (!isSessionValid() && state is AuthAuthenticated) {
      await logout();
    }
  }
}