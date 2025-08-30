# Prompt TRAE v2 — **INE Credential Scanner (Flutter, Offline, Android-first)**

> **Objetivo:** Generar una app móvil **100% offline** que escanee credenciales INE (frente y reverso), extraiga datos estructurados y lea QR Model 2. En esta primera fase el objetivo es **Android**, con arquitectura **cross‑platform (Flutter)** lista para extender a iOS sin cambiar el core.

---

## 0) Metadatos del proyecto
- **Nombre de proyecto:** `atom_ocr_ai_m`
- **ID de paquete (Android):** `mx.d3c.dev.atom_ocr_ai_m`
- **Lenguaje:** Flutter (Dart) + nativo Android (Kotlin) vía Platform Channels/FFI
- **Modo:** Offline estricto (sin red); si no hay conectividad, la app sigue funcionando.
- **Build:** Android 8.1+ (SDK 27+) recomendado; target SDK actual.

---

## 1) Stack técnico (offline, open‑source)
1) **Flutter UI** para toda la interfaz.
2) **Cámara y preview:** `camera` (o `camerax` vía plugin) con **análisis de frames** a baja resolución paralelo al preview.
3) **Lectura de QR (reverso):** **ZXing** embebido (Android: `zxing-android-embedded`) expuesto a Flutter; alternativa `qr_code_scanner` si cumple offline.
4) **OCR (frente y MRZ opcional):** **Tesseract** on-device (spa+eng). Android: `tesseract4android`/`tess-two` vía NDK; expuesto a Flutter.
5) **Procesamiento de imagen:** **OpenCV** (Android NDK) para: detección de documento, dewarp, binarización adaptativa, deblur, métricas de calidad, segmentación de firma y recorte de foto.
6) **Validadores/Reglas:** lógica Dart pura (regex, checksums, fechas).
7) **Base de datos segura:** **SQLCipher** para cifrado AES-256 de la base de datos SQLite local.
8) **Criptografía:** RSA-2048 para generación de claves públicas/privadas y AES-256 para cifrado de datos.
9) **Autenticación:** Biométrica (huella dactilar, reconocimiento facial) o PIN mediante `local_auth` plugin.
10) **Almacenamiento seguro de claves:** Android KeyStore / iOS Keychain para proteger claves privadas.

> **Nota:** No usar servicios cloud. Todos los modelos (`.traineddata` de Tesseract y libs nativas) se empaquetan en el APK/AAB. Los datos se almacenan de forma cifrada localmente.

---

## 2) Historias de usuario clave
- **US-01 (Escaneo guiado):** Como ciudadano, quiero una guía visual que me ayude a alinear la credencial para obtener una captura válida con retroalimentación en tiempo real (nitidez, enfoque, exposición, skew, glare).
- **US-02 (Extracción Frente):** Como operador, quiero extraer `${NOMBRE}`, `${SEXO}`, `${DOMICILIO}`, `${CLAVE_DE_ELECTOR}`, `${CURP}`, `${AÑO_DE_REGISTRO}`, `${FECHA_DE_NACIMIENTO}`, `${SECCION}`, `${VIGENCIA}`, **foto** y **firma** del frente.
- **US-03 (Lectura Reverso):** Como operador, quiero leer el **código QR Model 2** del reverso (obligatorio) y, de forma opcional, **MRZ**.
- **US-04 (Modo offline):** Como institución, necesito que todo funcione **sin Internet** y que los datos se procesen localmente.
- **US-05 (Exportación local):** Como operador, quiero revisar y exportar el JSON resultante al almacenamiento local o compartir por intent nativo (si procede).

---

## 3) Flujo del usuario
1. Pantalla de **inicio** → botón “Escanear Frente” / “Escanear Reverso”.
2. **Cámara con overlay**: marco con proporción de la credencial; indicadores en tiempo real (nitidez, exposición, skew, glare).
3. Auto-disparo o botón **capturar** cuando la calidad ≥ umbrales.
4. **Pipeline de procesamiento** (en segundo plano con indicador de progreso).
5. **Vista de verificación**: mostrar datos extraídos + foto/firma recortadas; permitir corrección manual campo a campo.
6. **Guardar/Exportar** JSON + imágenes recortadas (frente, reverso, foto, firma).

---

## 4) Requisitos funcionales (detallados)
### 4.1 Guía visual y calidad en tiempo real
- Overlay con marco del documento y reglas (“alinear bordes”, “evitar reflejos”).
- **Métricas** (cada ~200–300 ms):
  - **Nitidez:** Varianza del Laplaciano ≥ `V_LAP_MIN` (p.ej. 120).
  - **Exposición:** Histograma; brillo medio en rango [`B_MIN`,`B_MAX`].
  - **Skew:** Ángulo del rectángulo mínimo de contornos del documento ≤ `SKEW_MAX` (p.ej. 3°).
  - **Glare:** % de saturación > umbral en highlights ≤ `GLARE_MAX`.
- Semáforo: **Rojo/Ámbar/Verde** + micro‑tips.

### 4.2 Frente — extracción de datos
- **Detección del documento** (OpenCV): bordes → contornos → homografía (dewarp).
- **Zonificación/ROIs por plantilla INE** (JSON de layout por versión).
- **Preprocesado por ROI:** grayscale → blur ligero → **binarización adaptativa** (Sauvola/Nick) → dilate/erode según campo.
- **OCR Tesseract** (spa+eng, whitelist por campo).
- **Post-proceso por campo:** regex, normalización, validadores.
  - `${CURP}`: regex + validación de fecha/ENTIDAD.
  - `${CLAVE_DE_ELECTOR}`: patrón conocido; limpiar artefactos.
  - `${FECHA_DE_NACIMIENTO}`, `${AÑO_DE_REGISTRO}`, `${VIGENCIA}`: parse dd/mm/aaaa o aa.
  - `${SEXO}`: mapear {H/M} a {Hombre/Mujer}.
  - `${DOMICILIO}`: normalizar abreviaturas comunes.
- **Foto del titular**: recorte ROI; guardado como PNG/JPEG.
- **Firma**: segmentación por umbral adaptativo + apertura morfológica; export PNG con fondo blanco.

### 4.3 Reverso — QR y MRZ (opcional)
- **QR obligatorio**: ZXing (Model 2). Soportar desenfoque moderado y rotación.
- **MRZ opcional**: OCR + validación **ICAO 9303** (checksums 7‑3‑1).

---

## 5) Arquitectura y organización de código
```
/lib
  /ui
    camera_overlay.dart
    preview_screen.dart
    review_screen.dart
    auth_screen.dart        (autenticación biométrica/PIN)
    export_screen.dart      (exportación controlada)
    widgets/quality_badge.dart
  /state
    scan_cubit.dart         (o Riverpod/Bloc)
    auth_cubit.dart         (estado de autenticación)
  /services
    qr_service.dart         (canal a ZXing)
    ocr_service.dart        (canal a Tesseract)
    image_service.dart      (canal a OpenCV)
    template_loader.dart    (layouts INE)
    validators.dart         (CURP, fechas, etc.)
    crypto_service.dart     (cifrado AES-256/RSA-2048)
    database_service.dart   (SQLCipher + operaciones CRUD)
    auth_service.dart       (autenticación biométrica/PIN)
    keystore_service.dart   (Android KeyStore/iOS Keychain)
    export_service.dart     (exportación cifrada)
  /models
    ine_front_result.dart
    ine_back_result.dart
    quality_metrics.dart
    encrypted_record.dart   (modelo de datos cifrados)
    export_package.dart     (paquete de exportación)
  /utils
    file_io.dart
    crypto_utils.dart       (utilidades criptográficas)
  /database
    app_database.dart       (configuración SQLCipher)
    dao/                    (Data Access Objects)
/android
  (módulos nativos Kotlin + NDK para OpenCV/Tesseract/ZXing/Crypto)
/assets
  /tessdata  (spa.traineddata, eng.traineddata)
  /templates (ine_vX_layout.json)
  /config    (configuración de cifrado)
```

**Patrón:** UI (Flutter) ←→ **Capa de dominio** (Dart puro) ←→ **Capa nativa** (Kotlin/NDK).  
**Canales/FFI:** definir métodos `analyzeFrame()`, `dewarpAndCrop()`, `ocrRoi()`, `readQr()`.

---

## 6) Interfaz y accesibilidad
- **CameraX** en modo continuo; botón captura + autodisparo opcional.
- Overlays con alto contraste; textos ≥ 14sp; soporte **dark mode**.
- **Permisos**: `CAMERA`, almacenamiento (scoped storage).
- Mensajes de error claros y localizados (es-MX).

---

## 7) Rendimiento y límites
- Latencia de lectura **QR** < 200 ms (en frames estables).
- Pipeline frente (dewarp + OCR campos) **< 2.5 s** en gama media.
- Consumo de RAM objetivo **< 220 MB** en procesamiento.
- Apagar OCR en tiempo real; solo tras captura.
- Control térmico: limitar FPS de análisis a 8–12.

---

## 8) Validación y formato de salida
### 8.1 JSON de salida (frente) - Formato cifrado en base de datos
```json
{
  "id": "uuid-v4",
  "timestamp": "2024-01-01T12:00:00Z",
  "encrypted_data": "<AES-256 encrypted payload>",
  "hmac": "<HMAC-SHA256 for integrity>",
  "metadata": {
    "version": "1.0",
    "cipher": "AES-256-GCM",
    "key_id": "<RSA key identifier>"
  }
}
```

### 8.2 Payload descifrado (frente)
```json
{
  "nombre": "${NOMBRE}",
  "sexo": "${SEXO}",
  "domicilio": "${DOMICILIO}",
  "clave_de_elector": "${CLAVE_DE_ELECTOR}",
  "curp": "${CURP}",
  "anio_registro": "${AÑO_DE_REGISTRO}",
  "fecha_nacimiento": "${FECHA_DE_NACIMIENTO}",
  "seccion": "${SECCION}",
  "vigencia": "${VIGENCIA}",
  "foto_encrypted": "<base64 encrypted image>",
  "firma_encrypted": "<base64 encrypted image>",
  "quality": { "lap_var": 0, "brightness": 0, "skew_deg": 0, "glare_pct": 0 }
}
```

### 8.3 JSON reverso (cifrado)
```json
{
  "id": "uuid-v4",
  "timestamp": "2024-01-01T12:00:00Z",
  "encrypted_data": "<AES-256 encrypted: {qr_payload, mrz}>",
  "hmac": "<HMAC-SHA256 for integrity>",
  "front_record_id": "<uuid del registro frontal asociado>"
}
```

### 8.4 Paquete de exportación
```json
{
  "export_id": "uuid-v4",
  "timestamp": "2024-01-01T12:00:00Z",
  "records": [
    {
      "record_id": "uuid-v4",
      "encrypted_payload": "<AES-256 encrypted complete record>",
      "hmac": "<HMAC-SHA256>"
    }
  ],
  "export_key_encrypted": "<RSA-2048 encrypted AES key>",
  "signature": "<RSA digital signature>"
}
```

---

## 9) Templates INE (versionado)
- Archivo `templates/ine_vX_layout.json` con **coordenadas normalizadas** (0..1) por ROI: `nombre`, `sexo`, `domicilio`, `clave`, `curp`, `anio_registro`, `fecha_nac`, `seccion`, `vigencia`, `foto`, `firma`.
- Soportar múltiples variantes de diseño; seleccionar por **detección heurística** (distancias/artefactos) o por selección manual.

---

## 10) Seguridad y privacidad
- Todo local. No enviar datos fuera del dispositivo.
- Limpieza de temporales tras exportación (opt‑in).
- Registros mínimos y solo técnicos (sin PII en logs).

### 10.1 Sistema de cifrado de base de datos
- **Cifrado AES-256:** Toda la base de datos SQLite se cifra usando SQLCipher con AES-256.
- **Generación de claves RSA-2048:** Sistema de clave pública/privada para proteger las claves de cifrado AES.
- **Clave privada local:** La clave privada RSA permanece exclusivamente en el dispositivo móvil, almacenada en Android KeyStore/iOS Keychain.
- **Protección contra extracción:** Si la base de datos es extraída del dispositivo, permanece completamente ilegible sin la clave privada.

### 10.2 Autenticación y acceso
- **Autenticación biométrica:** Huella dactilar, reconocimiento facial o PIN para acceder a los datos.
- **Acceso completo de la app:** La aplicación autorizada tiene acceso completo para visualizar, consultar y agregar contenido.
- **Verificación de integridad:** HMAC para verificar que los datos no han sido modificados.

### 10.3 Exportación controlada
- **Proceso autorizado:** Solo mediante autenticación biométrica/PIN se permite la exportación.
- **Archivos cifrados:** Los archivos de exportación se cifran con AES-256.
- **Intercambio de claves:** La clave de cifrado se comparte mediante el sistema RSA de clave pública/privada.
- **Formato de exportación:** JSON cifrado + imágenes cifradas con metadatos de integridad.

---

## 11) Pruebas y QA
- **Unitarias** (Dart): validadores (CURP, fechas), parser QR.
- **Instrumentadas** (Android): cámara y canales nativos.
- **Conjuntos de imágenes de prueba** (frente/reverso) empaquetados en `dev_assets/` con diversas condiciones: baja luz, skew, glare, grano.
- **Criterios de aceptación:**
  - ≥ 95% lectura correcta de **QR** en reverso.
  - ≥ 90% exactitud de campos clave en frente con imágenes en foco.
  - Detección de **firma** y **foto** consistente (recorte dentro del ROI > 95%).

---

## 12) Flujo de seguridad y cifrado
### 12.1 Inicialización de la aplicación
1. **Primera ejecución**: Generar par de claves RSA-2048 y almacenar clave privada en KeyStore/Keychain.
2. **Configuración de base de datos**: Inicializar SQLCipher con clave AES-256 derivada de la clave RSA.
3. **Autenticación inicial**: Configurar método de autenticación biométrica o PIN.

### 12.2 Flujo de captura y almacenamiento
1. **Autenticación**: Verificar identidad antes de acceder a la cámara.
2. **Captura**: Procesar imagen según pipeline existente.
3. **Cifrado**: Cifrar datos extraídos y imágenes con AES-256.
4. **Almacenamiento**: Guardar en base de datos SQLCipher con HMAC para integridad.
5. **Limpieza**: Eliminar archivos temporales no cifrados.

### 12.3 Flujo de exportación
1. **Autenticación**: Verificar identidad biométrica/PIN.
2. **Selección**: Permitir seleccionar registros a exportar.
3. **Cifrado de exportación**: Crear paquete cifrado con AES-256.
4. **Intercambio de claves**: Generar clave de exportación protegida con RSA.
5. **Entrega**: Proporcionar archivo cifrado y clave por canales separados.

---

## 13) Tareas para el generador (TRAE v2)
1. **Crear proyecto Flutter** con la estructura indicada.
2. Implementar **sistema de cifrado**:
   - Generación de claves RSA-2048 y almacenamiento seguro.
   - Configuración de SQLCipher con AES-256.
   - Servicios de cifrado/descifrado para datos e imágenes.
3. Implementar **autenticación biométrica/PIN**:
   - Pantalla de configuración inicial.
   - Verificación antes de acceso a funciones sensibles.
4. Implementar **pantalla de cámara** con overlay y semáforo de calidad (usar métricas dummy primero y luego conectar a nativo).
5. Implementar **canal nativo** Android:
   - **ZXing** para `readQr(imageBytes, width, height, rotation)`.
   - **OpenCV** para `detectAndDewarp(docFrame)` y `measureQuality(docFrame)`.
   - **Tesseract** para `ocrRoi(croppedBytes, lang, whitelist)`.
   - **Crypto** para operaciones criptográficas nativas.
6. Implementar **pipeline de frente**: capturar → dewarp → extraer ROIs → OCR → post-proc → cifrar → almacenar.
7. Implementar **pipeline de reverso**: lectura QR (obligatoria) + MRZ opcional → cifrar → almacenar.
8. Añadir **validadores** y normalizadores de datos.
9. **Base de datos cifrada**: Configurar SQLCipher y DAOs para operaciones CRUD seguras.
10. **Pantalla de revisión** con corrección manual y funciones de gestión de registros.
11. **Sistema de exportación controlada** con cifrado y autenticación.
12. Scripts **Gradle** y empaquetado con assets (`tessdata`, `templates`, configuración de cifrado).

---

## 13) Dependencias (sugeridas)
- Flutter: `camera`, `path_provider`, `permission_handler`, `bloc` o `riverpod`, `json_serializable`, `local_auth`, `flutter_secure_storage`.
- Base de datos y cifrado: `sqflite_sqlcipher`, `crypto`, `pointycastle` (RSA/AES), `convert`.
- Nativo Android:
  - OpenCV (AAR/NDK).
  - ZXing (`zxing-android-embedded` o core).
  - Tesseract (`tesseract4android`/`tess-two`) + `spa.traineddata`, `eng.traineddata`.
  - SQLCipher for Android.
  - Android KeyStore APIs.
- Nativo iOS:
  - SQLCipher for iOS.
  - iOS Keychain Services.
  - iOS Security Framework.
- Evitar libs que requieran red/licencias online.

---

## 14) Esquema de base de datos cifrada
### 14.1 Tabla: encrypted_records
```sql
CREATE TABLE encrypted_records (
  id TEXT PRIMARY KEY,
  record_type TEXT NOT NULL, -- 'front' | 'back'
  timestamp INTEGER NOT NULL,
  encrypted_data BLOB NOT NULL,
  hmac TEXT NOT NULL,
  key_id TEXT NOT NULL,
  front_record_id TEXT, -- Para asociar reverso con frente
  FOREIGN KEY (front_record_id) REFERENCES encrypted_records(id)
);
```

### 14.2 Tabla: app_keys
```sql
CREATE TABLE app_keys (
  key_id TEXT PRIMARY KEY,
  key_type TEXT NOT NULL, -- 'rsa_public' | 'aes_master'
  created_at INTEGER NOT NULL,
  is_active INTEGER DEFAULT 1
);
```

### 14.3 Tabla: export_logs
```sql
CREATE TABLE export_logs (
  export_id TEXT PRIMARY KEY,
  timestamp INTEGER NOT NULL,
  record_ids TEXT NOT NULL, -- JSON array de IDs exportados
  export_key_hash TEXT NOT NULL,
  status TEXT DEFAULT 'completed'
);
```

---

## 15) Entregables
- Proyecto compilable **Android** con CI básico (Gradle).
- APK de **debug** con sistema de cifrado implementado.
- **Documentación de seguridad**: arquitectura de cifrado, gestión de claves, procedimientos de backup.
- Documentación técnica: cómo compilar, dónde colocar `tessdata`, cómo actualizar templates ROIs, cómo ajustar umbrales de calidad y configuración de cifrado.
- **Guía de exportación**: procedimientos para exportar datos cifrados y recuperación de claves.
- **Scripts de migración**: para actualizar bases de datos existentes al nuevo esquema cifrado.

---

### Notas finales
- **Prioridad de implementación**: 
  1. Sistema de cifrado y autenticación (base de seguridad)
  2. Reverso (QR) para cerrar el "camino feliz"
  3. OCR del frente con preprocesado
  4. Sistema de exportación controlada
- Mantener los **umbrales** en un archivo de configuración cifrado (`assets/config.json`).
- **Consideraciones de seguridad**:
  - Nunca almacenar claves privadas en texto plano
  - Implementar rotación de claves AES periódica
  - Validar integridad HMAC en cada operación de lectura
  - Limpiar memoria después de operaciones criptográficas
- **Testing de seguridad**:
  - Verificar que la base de datos extraída sea ilegible
  - Probar recuperación ante pérdida de autenticación biométrica
  - Validar que no queden rastros de datos sin cifrar en almacenamiento temporal

> **Fin del prompt. Genera el proyecto y el código base siguiendo estas especificaciones de seguridad.**
