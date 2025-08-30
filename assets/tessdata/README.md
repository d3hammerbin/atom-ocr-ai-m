# Tessdata Assets

Este directorio contiene los archivos de datos de entrenamiento de Tesseract OCR necesarios para el reconocimiento de texto en diferentes idiomas.

## Archivos Requeridos

### Idiomas Principales
- `spa.traineddata` - Español (requerido para documentos mexicanos)
- `eng.traineddata` - Inglés (respaldo y texto mixto)

### Configuración Especializada
- `osd.traineddata` - Detección de orientación y script
- `equ.traineddata` - Ecuaciones matemáticas (opcional)

## Instalación

1. Descargar los archivos desde el repositorio oficial de Tesseract:
   ```
   https://github.com/tesseract-ocr/tessdata/raw/main/spa.traineddata
   https://github.com/tesseract-ocr/tessdata/raw/main/eng.traineddata
   https://github.com/tesseract-ocr/tessdata/raw/main/osd.traineddata
   ```

2. Colocar los archivos en este directorio (`assets/tessdata/`)

3. Verificar que los archivos estén listados en `pubspec.yaml`:
   ```yaml
   flutter:
     assets:
       - assets/tessdata/
   ```

## Configuración de OCR

Los archivos se utilizan automáticamente por el `OcrService` con la siguiente configuración:

- **Idioma principal**: Español (`spa`)
- **Idioma secundario**: Inglés (`eng`)
- **Modo de reconocimiento**: PSM_AUTO (detección automática)
- **Nivel de confianza mínimo**: 60%

## Optimización

Para mejorar el rendimiento:

1. **Usar solo idiomas necesarios**: Incluir únicamente `spa.traineddata` y `eng.traineddata`
2. **Configurar whitelist**: Limitar caracteres reconocidos según el tipo de documento
3. **Ajustar DPI**: Usar imágenes de al menos 300 DPI para mejor precisión

## Troubleshooting

### Error: "Tessdata not found"
- Verificar que los archivos `.traineddata` estén en este directorio
- Confirmar que los assets estén declarados en `pubspec.yaml`
- Ejecutar `flutter clean` y `flutter pub get`

### Baja precisión de OCR
- Verificar calidad de imagen (mínimo 300 DPI)
- Ajustar preprocesamiento de imagen
- Considerar usar modelos específicos para documentos oficiales

## Licencia

Los archivos de Tessdata están bajo licencia Apache 2.0.
Ver: https://github.com/tesseract-ocr/tessdata/blob/main/LICENSE