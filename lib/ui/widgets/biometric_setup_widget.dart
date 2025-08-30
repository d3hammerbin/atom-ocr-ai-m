import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

/// Widget para configurar la autenticación biométrica
class BiometricSetupWidget extends StatefulWidget {
  final bool biometricAvailable;
  final List<BiometricType> availableBiometrics;
  final Function(bool enable) onSetupComplete;

  const BiometricSetupWidget({
    super.key,
    required this.biometricAvailable,
    required this.availableBiometrics,
    required this.onSetupComplete,
  });

  @override
  State<BiometricSetupWidget> createState() => _BiometricSetupWidgetState();
}

class _BiometricSetupWidgetState extends State<BiometricSetupWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;
  bool _enableBiometric = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(
      begin: 0.8,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutBack,
    ));

    _animationController.forward();

    // Si hay biometría disponible, habilitarla por defecto
    if (widget.biometricAvailable) {
      _enableBiometric = true;
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  String _getBiometricTypeText() {
    if (!widget.biometricAvailable || widget.availableBiometrics.isEmpty) {
      return 'No disponible';
    }

    final types = <String>[];
    for (final type in widget.availableBiometrics) {
      switch (type) {
        case BiometricType.face:
          types.add('Reconocimiento facial');
          break;
        case BiometricType.fingerprint:
          types.add('Huella dactilar');
          break;
        case BiometricType.iris:
          types.add('Reconocimiento de iris');
          break;
        case BiometricType.weak:
          types.add('Biometría débil');
          break;
        case BiometricType.strong:
          types.add('Biometría fuerte');
          break;
      }
    }

    return types.join(', ');
  }

  IconData _getBiometricIcon() {
    if (!widget.biometricAvailable || widget.availableBiometrics.isEmpty) {
      return Icons.no_accounts;
    }

    if (widget.availableBiometrics.contains(BiometricType.face)) {
      return Icons.face;
    } else if (widget.availableBiometrics.contains(BiometricType.fingerprint)) {
      return Icons.fingerprint;
    } else if (widget.availableBiometrics.contains(BiometricType.iris)) {
      return Icons.visibility;
    } else {
      return Icons.security;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _scaleAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: _scaleAnimation.value,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Icono principal
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.2),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.5),
                    width: 2,
                  ),
                ),
                child: Icon(
                  _getBiometricIcon(),
                  size: 60,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 24),

              // Título
              const Text(
                'Autenticación Biométrica',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 16),

              // Descripción
              if (widget.biometricAvailable) ...[
                Text(
                  'Tu dispositivo soporta: ${_getBiometricTypeText()}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Puedes usar la biometría para acceder más rápido a la aplicación.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
              ] else ...[
                Text(
                  'La autenticación biométrica no está disponible en este dispositivo.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Podrás usar tu PIN para acceder a la aplicación.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
              ],
              const SizedBox(height: 32),

              // Switch para habilitar/deshabilitar biometría
              if (widget.biometricAvailable) ...[
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Habilitar Biometría',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Acceso rápido y seguro',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.white.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: _enableBiometric,
                        onChanged: (value) {
                          setState(() {
                            _enableBiometric = value;
                          });
                        },
                        activeColor: Colors.white,
                        activeTrackColor: Colors.green.withValues(alpha: 0.5),
                        inactiveThumbColor: Colors.white.withValues(alpha: 0.7),
                        inactiveTrackColor: Colors.white.withValues(alpha: 0.3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // Información de seguridad
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.blue.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline,
                      color: Colors.white,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Información de Seguridad',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.biometricAvailable
                                ? 'Siempre podrás usar tu PIN como alternativa. Los datos biométricos se almacenan de forma segura en tu dispositivo.'
                                : 'Tu PIN será el único método de autenticación. Asegúrate de recordarlo.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white.withValues(alpha: 0.8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Botón de continuar
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    widget.onSetupComplete(_enableBiometric);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF1976D2),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 4,
                  ),
                  child: const Text(
                    'Completar Configuración',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Texto adicional
              Text(
                'Podrás cambiar esta configuración más tarde en los ajustes de la aplicación.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Widget para mostrar información sobre los tipos de biometría disponibles
class BiometricInfoCard extends StatelessWidget {
  final BiometricType type;
  final bool isAvailable;

  const BiometricInfoCard({
    super.key,
    required this.type,
    required this.isAvailable,
  });

  @override
  Widget build(BuildContext context) {
    String title;
    String description;
    IconData icon;

    switch (type) {
      case BiometricType.face:
        title = 'Reconocimiento Facial';
        description = 'Desbloquea con tu rostro';
        icon = Icons.face;
        break;
      case BiometricType.fingerprint:
        title = 'Huella Dactilar';
        description = 'Desbloquea con tu huella';
        icon = Icons.fingerprint;
        break;
      case BiometricType.iris:
        title = 'Reconocimiento de Iris';
        description = 'Desbloquea con tu iris';
        icon = Icons.visibility;
        break;
      case BiometricType.weak:
        title = 'Biometría Débil';
        description = 'Método biométrico básico';
        icon = Icons.security;
        break;
      case BiometricType.strong:
        title = 'Biometría Fuerte';
        description = 'Método biométrico avanzado';
        icon = Icons.verified_user;
        break;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: isAvailable
            ? Colors.green.withValues(alpha: 0.2)
            : Colors.grey.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isAvailable
              ? Colors.green.withValues(alpha: 0.5)
              : Colors.grey.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: Colors.white,
            size: 32,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          Icon(
            isAvailable ? Icons.check_circle : Icons.cancel,
            color: isAvailable ? Colors.green : Colors.grey,
            size: 24,
          ),
        ],
      ),
    );
  }
}