import 'package:flutter/material.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:developer' as developer;

import '../models/encrypted_record.dart';
import '../models/document_type.dart';
import '../services/ocr_service.dart';
import '../services/qr_service.dart';
import '../services/database_service.dart';
import '../services/crypto_service.dart';
import '../services/keystore_service.dart';

/// Pantalla para revisar y confirmar imágenes capturadas
class ReviewScreen extends StatefulWidget {
  final String frontImagePath;
  final String? backImagePath;
  final String documentType;
  final Map<String, dynamic>? captureMetadata;

  const ReviewScreen({
    super.key,
    required this.frontImagePath,
    this.backImagePath,
    required this.documentType,
    this.captureMetadata,
  });

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;
  late OCRService _ocrService;
  late QRService _qrService;
  late DatabaseService _databaseService;
  late CryptoService _cryptoService;

  bool _isProcessing = false;
  bool _isSaving = false;
  OCRResult? _frontOCRResult;
  OCRResult? _backOCRResult;
  final List<QRResult> _qrResults = [];
  INEData? _ineData;
  PassportData? _passportData;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: widget.backImagePath != null ? 2 : 1,
      vsync: this,
    );
    
    _ocrService = OCRService();
    _qrService = QRService();
    _databaseService = DatabaseService();
    _cryptoService = CryptoService(KeystoreService());
    
    _initializeServices();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _initializeServices() async {
    try {
      await _ocrService.initialize();
      await _qrService.initialize();
      await _processImages();
    } catch (e) {
      setState(() {
        _errorMessage = 'Error al inicializar servicios: $e';
      });
    }
  }

  Future<void> _processImages() async {
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    try {
      // Procesar imagen frontal
      await _processFrontImage();
      
      // Procesar imagen trasera si existe
      if (widget.backImagePath != null) {
        await _processBackImage();
      }
      
      // Detectar códigos QR
      await _detectQRCodes();
      
      // Extraer datos específicos del documento
      await _extractDocumentData();
    } catch (e) {
      setState(() {
        _errorMessage = 'Error al procesar imágenes: $e';
      });
    } finally {
      setState(() {
        _isProcessing = false;
      });
    }
  }

  Future<void> _processFrontImage() async {
    try {
      final documentType = _getDocumentType();
      _frontOCRResult = await _ocrService.processImage(
        widget.frontImagePath,
        documentType: documentType,
        mode: OCRMode.accurate,
      );
    } catch (e) {
      developer.log('Error procesando imagen frontal: $e', name: 'ReviewScreen');
    }
  }

  Future<void> _processBackImage() async {
    if (widget.backImagePath == null) return;
    
    try {
      final documentType = _getDocumentType();
      _backOCRResult = await _ocrService.processImage(
        widget.backImagePath!,
        documentType: documentType,
        mode: OCRMode.accurate,
      );
    } catch (e) {
      developer.log('Error procesando imagen trasera: $e', name: 'ReviewScreen');
    }
  }

  Future<void> _detectQRCodes() async {
    try {
      // Detectar QR en imagen frontal
      final frontQRs = await _qrService.detectQRCodes(widget.frontImagePath);
      _qrResults.addAll(frontQRs);
      
      // Detectar QR en imagen trasera si existe
      if (widget.backImagePath != null) {
        final backQRs = await _qrService.detectQRCodes(widget.backImagePath!);
        _qrResults.addAll(backQRs);
      }
    } catch (e) {
      developer.log('Error detectando códigos QR: $e', name: 'ReviewScreen');
    }
  }

  Future<void> _extractDocumentData() async {
    try {
      final documentType = _getDocumentType();
      
      switch (documentType) {
        case DocumentType.ine:
          await _extractINEData();
          break;
        case DocumentType.passport:
          await _extractPassportData();
          break;
        default:
          break;
      }
    } catch (e) {
      developer.log('Error extrayendo datos del documento: $e', name: 'ReviewScreen');
    }
  }

  Future<void> _extractINEData() async {
    try {
      INEData? frontData;
      INEData? backData;
      
      if (_frontOCRResult != null) {
        frontData = await _ocrService.extractINEData(
          widget.frontImagePath,
          isFront: true,
        );
      }
      
      if (widget.backImagePath != null && _backOCRResult != null) {
        backData = await _ocrService.extractINEData(
          widget.backImagePath!,
          isFront: false,
        );
      }
      
      // Combinar datos del frente y reverso
      _ineData = INEData(
        name: frontData?.name,
        curp: frontData?.curp,
        electorKey: frontData?.electorKey,
        address: backData?.address,
        birthDate: backData?.birthDate,
        isFront: true,
      );
    } catch (e) {
      developer.log('Error extrayendo datos de INE: $e', name: 'ReviewScreen');
    }
  }

  Future<void> _extractPassportData() async {
    try {
      if (_frontOCRResult != null) {
        _passportData = await _ocrService.extractPassportData(
          widget.frontImagePath,
        );
      }
    } catch (e) {
      developer.log('Error extrayendo datos de pasaporte: $e', name: 'ReviewScreen');
    }
  }

  DocumentType _getDocumentType() {
    switch (widget.documentType.toLowerCase()) {
      case 'ine':
        return DocumentType.ine;
      case 'passport':
        return DocumentType.passport;
      case 'license':
        return DocumentType.license;
      default:
        return DocumentType.other;
    }
  }

  Future<void> _saveRecord() async {
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      // Crear metadatos del registro
      final metadata = {
        'documentType': widget.documentType,
        'captureTimestamp': DateTime.now().toIso8601String(),
        'hasBackImage': widget.backImagePath != null,
        'ocrConfidence': {
          'front': _frontOCRResult?.confidence,
          'back': _backOCRResult?.confidence,
        },
        'qrCodesFound': _qrResults.length,
        'extractedData': {
          if (_ineData != null) 'ine': {
            'hasName': _ineData!.name != null,
            'hasCURP': _ineData!.curp != null,
            'hasElectorKey': _ineData!.electorKey != null,
            'hasAddress': _ineData!.address != null,
            'hasBirthDate': _ineData!.birthDate != null,
          },
          if (_passportData != null) 'passport': {
            'hasSurname': _passportData!.surname != null,
            'hasGivenNames': _passportData!.givenNames != null,
            'hasPassportNumber': _passportData!.passportNumber != null,
            'hasNationality': _passportData!.nationality != null,
          },
        },
        ...?widget.captureMetadata,
      };

      // Crear datos del registro
      final recordData = {
        'frontImagePath': widget.frontImagePath,
        if (widget.backImagePath != null) 'backImagePath': widget.backImagePath,
        'ocrResults': {
          if (_frontOCRResult != null) 'front': {
            'text': _frontOCRResult!.text,
            'confidence': _frontOCRResult!.confidence,
            'processingTime': _frontOCRResult!.processingTime.inMilliseconds,
          },
          if (_backOCRResult != null) 'back': {
            'text': _backOCRResult!.text,
            'confidence': _backOCRResult!.confidence,
            'processingTime': _backOCRResult!.processingTime.inMilliseconds,
          },
        },
        'qrResults': _qrResults.map((qr) => {
          'data': qr.data,
          'type': qr.type.name,
          'confidence': qr.confidence,
        }).toList(),
        if (_ineData != null) 'ineData': {
          'name': _ineData!.name,
          'curp': _ineData!.curp,
          'electorKey': _ineData!.electorKey,
          'address': _ineData!.address,
          'birthDate': _ineData!.birthDate,
        },
        if (_passportData != null) 'passportData': {
          'surname': _passportData!.surname,
          'givenNames': _passportData!.givenNames,
          'passportNumber': _passportData!.passportNumber,
          'nationality': _passportData!.nationality,
          'birthDate': _passportData!.birthDate,
          'sex': _passportData!.sex,
          'expiryDate': _passportData!.expiryDate,
        },
      };

      // Cifrar y guardar en la base de datos
      final recordDataJson = json.encode(recordData);
      final encryptionResult = await _cryptoService.encryptImageData(
        imageData: Uint8List.fromList(recordDataJson.codeUnits),
        metadata: metadata,
      );
      
      if (!encryptionResult.success) {
        throw Exception('Error cifrando datos: ${encryptionResult.error}');
      }
      
      // Crear registro cifrado
      final now = DateTime.now();
      final encryptedRecord = EncryptedRecord(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        timestamp: now.millisecondsSinceEpoch,
        recordType: 'document_capture',
        encryptedData: encryptionResult.encryptedImageData!,
        dataIV: encryptionResult.imageIV!,
        encryptedMetadata: encryptionResult.encryptedMetadata!,
        metadataIV: encryptionResult.metadataIV!,
        encryptedAESKey: encryptionResult.encryptedAESKey!,
        encryptedHMACKey: encryptionResult.encryptedHMACKey!,
        hmac: encryptionResult.hmac!,
        createdAt: now.millisecondsSinceEpoch,
        updatedAt: now.millisecondsSinceEpoch,
      );

      await _databaseService.insertEncryptedRecord(encryptedRecord);

      // Mostrar confirmación y regresar
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Registro guardado exitosamente'),
            backgroundColor: Colors.green,
          ),
        );
        
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error al guardar registro: $e';
      });
    } finally {
      setState(() {
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Revisar ${widget.documentType.toUpperCase()}'),
        backgroundColor: Theme.of(context).primaryColor,
        foregroundColor: Colors.white,
        bottom: widget.backImagePath != null
            ? TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(text: 'Frente', icon: Icon(Icons.credit_card)),
                  Tab(text: 'Reverso', icon: Icon(Icons.flip_to_back)),
                ],
              )
            : null,
      ),
      body: _isProcessing
          ? const _LoadingView()
          : _errorMessage != null
              ? _ErrorView(message: _errorMessage!, onRetry: _processImages)
              : _buildContent(),
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  Widget _buildContent() {
    if (widget.backImagePath != null) {
      return TabBarView(
        controller: _tabController,
        children: [
          _buildImageReview(widget.frontImagePath, _frontOCRResult, true),
          _buildImageReview(widget.backImagePath!, _backOCRResult, false),
        ],
      );
    } else {
      return _buildImageReview(widget.frontImagePath, _frontOCRResult, true);
    }
  }

  Widget _buildImageReview(String imagePath, OCRResult? ocrResult, bool isFront) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Imagen
          _buildImageCard(imagePath),
          const SizedBox(height: 16),
          
          // Resultados OCR
          if (ocrResult != null) _buildOCRResults(ocrResult),
          
          // Códigos QR (solo en frente)
          if (isFront && _qrResults.isNotEmpty) _buildQRResults(),
          
          // Datos extraídos
          if (isFront) _buildExtractedData(),
        ],
      ),
    );
  }

  Widget _buildImageCard(String imagePath) {
    return Card(
      elevation: 4,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(
          File(imagePath),
          width: double.infinity,
          height: 200,
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  Widget _buildOCRResults(OCRResult ocrResult) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.text_fields, color: Colors.blue),
                const SizedBox(width: 8),
                const Text(
                  'Texto Reconocido',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                _buildConfidenceChip(ocrResult.confidence),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey[300]!),
              ),
              child: Text(
                ocrResult.text.isNotEmpty ? ocrResult.text : 'No se detectó texto',
                style: const TextStyle(fontSize: 14),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tiempo de procesamiento: ${ocrResult.processingTime.inMilliseconds}ms',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQRResults() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.qr_code, color: Colors.green),
                const SizedBox(width: 8),
                Text(
                  'Códigos QR (${_qrResults.length})',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ..._qrResults.map((qr) => _buildQRItem(qr)),
          ],
        ),
      ),
    );
  }

  Widget _buildQRItem(QRResult qr) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.green[50],
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.green[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                qr.type.displayName,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              _buildConfidenceChip(qr.confidence),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            qr.data,
            style: const TextStyle(fontSize: 12),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildExtractedData() {
    if (_ineData == null && _passportData == null) {
      return const SizedBox.shrink();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.person, color: Colors.orange),
                const SizedBox(width: 8),
                const Text(
                  'Datos Extraídos',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_ineData != null) _buildINEData(),
            if (_passportData != null) _buildPassportData(),
          ],
        ),
      ),
    );
  }

  Widget _buildINEData() {
    return Column(
      children: [
        if (_ineData!.name != null)
          _buildDataRow('Nombre', _ineData!.name!),
        if (_ineData!.curp != null)
          _buildDataRow('CURP', _ineData!.curp!),
        if (_ineData!.electorKey != null)
          _buildDataRow('Clave de Elector', _ineData!.electorKey!),
        if (_ineData!.address != null)
          _buildDataRow('Domicilio', _ineData!.address!),
        if (_ineData!.birthDate != null)
          _buildDataRow('Fecha de Nacimiento', _ineData!.birthDate!),
      ],
    );
  }

  Widget _buildPassportData() {
    return Column(
      children: [
        if (_passportData!.surname != null)
          _buildDataRow('Apellidos', _passportData!.surname!),
        if (_passportData!.givenNames != null)
          _buildDataRow('Nombres', _passportData!.givenNames!),
        if (_passportData!.passportNumber != null)
          _buildDataRow('Número de Pasaporte', _passportData!.passportNumber!),
        if (_passportData!.nationality != null)
          _buildDataRow('Nacionalidad', _passportData!.nationality!),
        if (_passportData!.birthDate != null)
          _buildDataRow('Fecha de Nacimiento', _passportData!.birthDate!),
        if (_passportData!.sex != null)
          _buildDataRow('Sexo', _passportData!.sex!),
        if (_passportData!.expiryDate != null)
          _buildDataRow('Fecha de Expiración', _passportData!.expiryDate!),
      ],
    );
  }

  Widget _buildDataRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Text(value),
          ),
        ],
      ),
    );
  }

  Widget _buildConfidenceChip(double confidence) {
    Color color;
    String text;
    
    if (confidence > 0.8) {
      color = Colors.green;
      text = 'Alta';
    } else if (confidence > 0.6) {
      color = Colors.orange;
      text = 'Media';
    } else {
      color = Colors.red;
      text = 'Baja';
    }
    
    return Chip(
      label: Text(
        text,
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
      backgroundColor: color,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 4,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 2,
            child: ElevatedButton(
              onPressed: _isSaving ? null : _saveRecord,
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).primaryColor,
                foregroundColor: Colors.white,
              ),
              child: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Text('Guardar Registro'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Vista de carga
class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text(
            'Procesando imágenes...',
            style: TextStyle(fontSize: 16),
          ),
          SizedBox(height: 8),
          Text(
            'Esto puede tomar unos momentos',
            style: TextStyle(fontSize: 14, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}

/// Vista de error
class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorView({
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline,
              size: 64,
              color: Colors.red,
            ),
            const SizedBox(height: 16),
            Text(
              'Error al procesar',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: const TextStyle(color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: onRetry,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}