import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Widget para entrada de PIN con validación y confirmación
class PinInputWidget extends StatefulWidget {
  final Function(String pin) onPinComplete;
  final String title;
  final String subtitle;
  final bool isSetup;
  final int pinLength;

  const PinInputWidget({
    super.key,
    required this.onPinComplete,
    required this.title,
    required this.subtitle,
    this.isSetup = false,
    this.pinLength = 6,
  });

  @override
  State<PinInputWidget> createState() => _PinInputWidgetState();
}

class _PinInputWidgetState extends State<PinInputWidget>
    with SingleTickerProviderStateMixin {
  final List<TextEditingController> _controllers = [];
  final List<FocusNode> _focusNodes = [];
  late AnimationController _animationController;
  late Animation<double> _shakeAnimation;

  String _firstPin = '';
  bool _isConfirming = false;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _shakeAnimation = Tween<double>(
      begin: 0,
      end: 10,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.elasticIn,
    ));

    // Inicializar controladores y focus nodes
    for (int i = 0; i < widget.pinLength; i++) {
      _controllers.add(TextEditingController());
      _focusNodes.add(FocusNode());
    }

    // Auto-focus en el primer campo
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_focusNodes.isNotEmpty) {
        _focusNodes[0].requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    for (var controller in _controllers) {
      controller.dispose();
    }
    for (var node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _onPinChanged(int index, String value) {
    if (value.isNotEmpty) {
      // Mover al siguiente campo
      if (index < widget.pinLength - 1) {
        _focusNodes[index + 1].requestFocus();
      } else {
        // PIN completo
        _focusNodes[index].unfocus();
        _handlePinComplete();
      }
    }
  }

  void _onPinBackspace(int index) {
    if (index > 0 && _controllers[index].text.isEmpty) {
      _focusNodes[index - 1].requestFocus();
    }
  }

  String _getCurrentPin() {
    return _controllers.map((controller) => controller.text).join();
  }

  void _clearPin() {
    for (var controller in _controllers) {
      controller.clear();
    }
    _focusNodes[0].requestFocus();
  }

  void _showError(String message) {
    setState(() {
      _errorMessage = message;
    });
    _animationController.forward().then((_) {
      _animationController.reverse();
    });
    _clearPin();
  }

  void _handlePinComplete() async {
    final currentPin = _getCurrentPin();
    
    if (currentPin.length != widget.pinLength) {
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (widget.isSetup) {
        if (!_isConfirming) {
          // Primera entrada del PIN
          if (_validatePin(currentPin)) {
            _firstPin = currentPin;
            _isConfirming = true;
            _clearPin();
            setState(() {
              _isLoading = false;
            });
            return;
          } else {
            _showError('El PIN debe tener ${widget.pinLength} dígitos');
            setState(() {
              _isLoading = false;
            });
            return;
          }
        } else {
          // Confirmación del PIN
          if (currentPin == _firstPin) {
            // PIN confirmado correctamente
            await Future.delayed(const Duration(milliseconds: 300));
            widget.onPinComplete(currentPin);
          } else {
            _showError('Los PINs no coinciden. Inténtalo de nuevo.');
            _isConfirming = false;
            _firstPin = '';
          }
        }
      } else {
        // Autenticación con PIN existente
        await Future.delayed(const Duration(milliseconds: 300));
        widget.onPinComplete(currentPin);
      }
    } catch (e) {
      _showError('Error al procesar el PIN');
    }

    setState(() {
      _isLoading = false;
    });
  }

  bool _validatePin(String pin) {
    // Validar que el PIN tenga la longitud correcta
    if (pin.length != widget.pinLength) {
      return false;
    }

    // Validar que solo contenga dígitos
    if (!RegExp(r'^[0-9]+$').hasMatch(pin)) {
      return false;
    }

    // Validar que no sea un patrón muy simple
    if (_isSimplePattern(pin)) {
      return false;
    }

    return true;
  }

  bool _isSimplePattern(String pin) {
    // Verificar secuencias (123456, 654321)
    bool isAscending = true;
    bool isDescending = true;
    bool allSame = true;

    for (int i = 1; i < pin.length; i++) {
      int current = int.parse(pin[i]);
      int previous = int.parse(pin[i - 1]);

      if (current != previous + 1) isAscending = false;
      if (current != previous - 1) isDescending = false;
      if (current != previous) allSame = false;
    }

    return isAscending || isDescending || allSame;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _shakeAnimation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(_shakeAnimation.value, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Título
              Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),

              // Subtítulo
              Text(
                _isConfirming ? 'Confirma tu PIN' : widget.subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 32),

              // Campos de PIN
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(
                  widget.pinLength,
                  (index) => _PinDigitField(
                    controller: _controllers[index],
                    focusNode: _focusNodes[index],
                    onChanged: (value) => _onPinChanged(index, value),
                    onBackspace: () => _onPinBackspace(index),
                    isLoading: _isLoading,
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Mensaje de error
              if (_errorMessage != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.red.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_errorMessage != null)
                const SizedBox(height: 16),

              // Indicador de carga
              if (_isLoading)
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                ),
              if (_isLoading)
                const SizedBox(height: 16),

              // Instrucciones adicionales para setup
              if (widget.isSetup && !_isConfirming)
                Text(
                  'El PIN debe tener ${widget.pinLength} dígitos y no puede ser una secuencia simple',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.6),
                  ),
                ),

              // Botón para limpiar (solo en modo setup)
              if (widget.isSetup && _isConfirming)
                const SizedBox(height: 16),
              if (widget.isSetup && _isConfirming)
                TextButton(
                  onPressed: () {
                    setState(() {
                      _isConfirming = false;
                      _firstPin = '';
                      _errorMessage = null;
                    });
                    _clearPin();
                  },
                  child: const Text(
                    'Cambiar PIN',
                    style: TextStyle(
                      color: Colors.white,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Campo individual para un dígito del PIN
class _PinDigitField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final Function(String) onChanged;
  final VoidCallback onBackspace;
  final bool isLoading;

  const _PinDigitField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onBackspace,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      height: 60,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: focusNode.hasFocus
              ? Colors.white
              : Colors.white.withValues(alpha: 0.5),
          width: 2,
        ),
      ),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        enabled: !isLoading,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(1),
        ],
        decoration: const InputDecoration(
          border: InputBorder.none,
          counterText: '',
        ),
        onChanged: (value) {
          if (value.isNotEmpty) {
            onChanged(value);
          }
        },
        onTap: () {
          // Seleccionar todo el texto al hacer tap
          controller.selection = TextSelection(
            baseOffset: 0,
            extentOffset: controller.text.length,
          );
        },
        onSubmitted: (value) {
          if (value.isEmpty) {
            onBackspace();
          }
        },
      ),
    );
  }
}