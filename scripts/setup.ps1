# ATOM OCR AI - Script de Configuracion
# Automatiza la configuracion inicial del proyecto

param(
    [Parameter(Mandatory=$false)]
    [switch]$SkipTessdata,
    
    [Parameter(Mandatory=$false)]
    [switch]$SkipAndroidSetup,
    
    [Parameter(Mandatory=$false)]
    [switch]$Force
)

# Configuracion
$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$SetupTimestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$LogFile = "$ProjectRoot\logs\setup_$SetupTimestamp.log"

# URLs de descarga para Tessdata
$TessdataUrls = @{
    "spa.traineddata" = "https://github.com/tesseract-ocr/tessdata/raw/main/spa.traineddata"
    "eng.traineddata" = "https://github.com/tesseract-ocr/tessdata/raw/main/eng.traineddata"
    "osd.traineddata" = "https://github.com/tesseract-ocr/tessdata/raw/main/osd.traineddata"
}

# Crear directorio de logs si no existe
if (!(Test-Path "$ProjectRoot\logs")) {
    New-Item -ItemType Directory -Path "$ProjectRoot\logs" -Force | Out-Null
}

# Funcion para logging
function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $LogEntry = "[$Timestamp] [$Level] $Message"
    Write-Host $LogEntry -ForegroundColor $(switch($Level) {
        "ERROR" { "Red" }
        "WARNING" { "Yellow" }
        "SUCCESS" { "Green" }
        default { "White" }
    })
    Add-Content -Path $LogFile -Value $LogEntry
}

# Funcion para ejecutar comandos con logging
function Invoke-Command-WithLog {
    param([string]$Command, [string]$Description)
    Write-Log "Ejecutando: $Description" "INFO"
    Write-Log "Comando: $Command" "DEBUG"
    
    try {
        Invoke-Expression $Command
        if ($LASTEXITCODE -ne 0) {
            throw "El comando fallo con codigo de salida: $LASTEXITCODE"
        }
        Write-Log "Completado: $Description" "SUCCESS"
    } catch {
        Write-Log "Error en: $Description - $($_.Exception.Message)" "ERROR"
        throw
    }
}

# Funcion para verificar prerrequisitos
function Test-Prerequisites {
    Write-Log "Verificando prerrequisitos del sistema..." "INFO"
    
    # Verificar Flutter
    try {
        $flutterVersion = flutter --version 2>&1 | Select-String "Flutter" | Select-Object -First 1
        Write-Log "Flutter encontrado: $flutterVersion" "SUCCESS"
    } catch {
        Write-Log "Flutter no encontrado" "ERROR"
        Write-Log "Instalar Flutter SDK desde: https://flutter.dev/docs/get-started/install" "ERROR"
        throw "Flutter SDK requerido"
    }
    
    # Verificar Dart
    try {
        $dartVersion = dart --version 2>&1
        Write-Log "Dart encontrado: $dartVersion" "SUCCESS"
    } catch {
        Write-Log "Dart no encontrado" "ERROR"
        throw "Dart SDK requerido"
    }
    
    # Verificar Git
    try {
        $gitVersion = git --version 2>&1
        Write-Log "Git encontrado: $gitVersion" "SUCCESS"
    } catch {
        Write-Log "Git no encontrado" "WARNING"
        Write-Log "Git recomendado para control de versiones" "WARNING"
    }
    
    # Verificar Android SDK (si no se omite)
    if (!$SkipAndroidSetup) {
        if ($env:ANDROID_HOME -or $env:ANDROID_SDK_ROOT) {
            Write-Log "Android SDK configurado" "SUCCESS"
        } else {
            Write-Log "Android SDK no configurado" "WARNING"
            Write-Log "Configurar ANDROID_HOME o usar -SkipAndroidSetup" "WARNING"
        }
    }
}

# Funcion para configurar estructura de directorios
function Initialize-ProjectStructure {
    Write-Log "Configurando estructura de directorios..." "INFO"
    
    $directories = @(
        "assets\tessdata",
        "assets\templates",
        "assets\images",
        "logs",
        "build\outputs",
        "test\unit",
        "test\integration",
        "test\fixtures"
    )
    
    foreach ($dir in $directories) {
        $fullPath = "$ProjectRoot\$dir"
        if (!(Test-Path $fullPath)) {
            New-Item -ItemType Directory -Path $fullPath -Force | Out-Null
            Write-Log "Creado directorio: $dir" "SUCCESS"
        } else {
            Write-Log "Directorio existe: $dir" "INFO"
        }
    }
}

# Funcion para descargar archivos Tessdata
function Install-TessdataFiles {
    if ($SkipTessdata) {
        Write-Log "Omitiendo descarga de archivos Tessdata" "INFO"
        return
    }
    
    Write-Log "Descargando archivos Tessdata..." "INFO"
    $tessdataDir = "$ProjectRoot\assets\tessdata"
    
    foreach ($file in $TessdataUrls.Keys) {
        $filePath = "$tessdataDir\$file"
        $url = $TessdataUrls[$file]
        
        if ((Test-Path $filePath) -and !$Force) {
            Write-Log "Archivo existe: $file" "INFO"
            continue
        }
        
        try {
            Write-Log "Descargando: $file" "INFO"
            Invoke-WebRequest -Uri $url -OutFile $filePath -UseBasicParsing
            
            # Verificar tamaño del archivo
            $fileSize = (Get-Item $filePath).Length / 1MB
            if ($fileSize -lt 0.5) {
                throw "Archivo demasiado pequeño, posible descarga incompleta"
            }
            
            Write-Log "Descargado: $file ($([math]::Round($fileSize, 2)) MB)" "SUCCESS"
        } catch {
            $errorMsg = $_.Exception.Message
            Write-Log "Error descargando $file - $errorMsg" "ERROR"
            Write-Log "Descargar manualmente desde: $url" "WARNING"
        }
    }
}

# Funcion para instalar dependencias Flutter
function Install-FlutterDependencies {
    Write-Log "Instalando dependencias de Flutter..." "INFO"
    
    Set-Location $ProjectRoot
    
    # Limpiar cache si es forzado
    if ($Force) {
        Invoke-Command-WithLog "flutter clean" "Limpiar cache de Flutter"
    }
    
    # Obtener dependencias
    Invoke-Command-WithLog "flutter pub get" "Obtener dependencias"
    
    # Verificar dependencias criticas
    Write-Log "Verificando dependencias criticas..." "INFO"
    $pubspecContent = Get-Content "pubspec.yaml" -Raw
    
    $criticalDeps = @{
        "sqflite_sqlcipher" = "Base de datos cifrada"
        "local_auth" = "Autenticacion biometrica"
        "camera" = "Captura de camara"
        "google_mlkit_text_recognition" = "Reconocimiento de texto OCR"
        "google_mlkit_barcode_scanning" = "Escaneo de codigos QR"
        "image" = "Procesamiento de imagenes"
        "crypto" = "Operaciones criptograficas"
        "path_provider" = "Acceso al sistema de archivos"
        "permission_handler" = "Gestion de permisos"
        "provider" = "Gestion de estado"
    }
    
    foreach ($dep in $criticalDeps.Keys) {
        if ($pubspecContent -match $dep) {
            Write-Log "Encontrado: $dep - $($criticalDeps[$dep])" "SUCCESS"
        } else {
            Write-Log "Faltante: $dep - $($criticalDeps[$dep])" "WARNING"
        }
    }
}

# Funcion para configurar Android
function Setup-AndroidConfiguration {
    if ($SkipAndroidSetup) {
        Write-Log "Omitiendo configuracion de Android" "INFO"
        return
    }
    
    Write-Log "Configurando Android..." "INFO"
    
    # Verificar dispositivos/emuladores
    try {
        $devices = flutter devices 2>&1
        if ($devices -match "android") {
            Write-Log "Dispositivos Android detectados" "SUCCESS"
        } else {
            Write-Log "No se detectaron dispositivos Android" "WARNING"
            Write-Log "Conectar dispositivo o iniciar emulador" "INFO"
        }
    } catch {
        Write-Log "Error verificando dispositivos Android" "WARNING"
    }
}

# Funcion para generar archivos de configuracion
function Generate-ConfigurationFiles {
    Write-Log "Generando archivos de configuracion..." "INFO"
    
    # Crear archivo .env de ejemplo si no existe
    $envFile = "$ProjectRoot\.env.example"
    if (!(Test-Path $envFile)) {
        $envContent = @'
# ATOM OCR AI - Configuracion de Entorno
# Copiar a .env y configurar valores apropiados

# Base de datos
DB_PASSWORD=your_secure_database_password_here
DB_ENCRYPTION_KEY=your_32_character_encryption_key

# Configuracion de seguridad
RSA_KEY_SIZE=2048
AES_KEY_SIZE=256
HASH_ITERATIONS=10000

# OCR Configuration
TESSDATA_PATH=assets/tessdata
OCR_LANGUAGE=spa+eng
OCR_CONFIDENCE_THRESHOLD=70

# Configuracion de camara
CAMERA_RESOLUTION_WIDTH=1920
CAMERA_RESOLUTION_HEIGHT=1080
IMAGE_QUALITY=85

# Configuracion de exportacion
EXPORT_MAX_FILE_SIZE=50MB
EXPORT_COMPRESSION_LEVEL=6

# Debug (solo desarrollo)
DEBUG_MODE=false
LOG_LEVEL=INFO
'@
        Set-Content -Path $envFile -Value $envContent
        Write-Log "Creado archivo .env.example" "SUCCESS"
    }
    
    # Crear archivo de configuracion de VSCode si no existe
    $vscodeDir = "$ProjectRoot\.vscode"
    if (!(Test-Path $vscodeDir)) {
        New-Item -ItemType Directory -Path $vscodeDir -Force | Out-Null
    }
    
    $launchFile = "$vscodeDir\launch.json"
    if (!(Test-Path $launchFile)) {
        $launchContent = @'
{
    "version": "0.2.0",
    "configurations": [
        {
            "name": "ATOM OCR AI (Debug)",
            "request": "launch",
            "type": "dart",
            "program": "lib/main.dart",
            "args": ["--debug"]
        },
        {
            "name": "ATOM OCR AI (Release)",
            "request": "launch",
            "type": "dart",
            "program": "lib/main.dart",
            "flutterMode": "release"
        }
    ]
}
'@
        Set-Content -Path $launchFile -Value $launchContent
        Write-Log "Creado archivo launch.json para VSCode" "SUCCESS"
    }
}

# Funcion para ejecutar verificaciones finales
function Test-FinalVerification {
    Write-Log "Ejecutando verificaciones finales..." "INFO"
    
    Set-Location $ProjectRoot
    
    # Verificar que el proyecto compile
    try {
        Invoke-Command-WithLog "flutter analyze" "Analisis estatico de codigo"
    } catch {
        Write-Log "Advertencias encontradas en analisis de codigo" "WARNING"
    }
    
    # Verificar doctor de Flutter
    try {
        $doctorOutput = flutter doctor 2>&1
        Write-Log "Estado de Flutter Doctor:" "INFO"
        Write-Log $doctorOutput "INFO"
    } catch {
        Write-Log "Error ejecutando flutter doctor" "WARNING"
    }
}

# Funcion principal
function Main {
    try {
        Write-Log "=== ATOM OCR AI - Script de Configuracion ===" "INFO"
        Write-Log "Directorio del proyecto: $ProjectRoot" "INFO"
        Write-Log "Timestamp: $SetupTimestamp" "INFO"
        
        # Ejecutar pasos de configuracion
        Test-Prerequisites
        Initialize-ProjectStructure
        Install-TessdataFiles
        Install-FlutterDependencies
        Setup-AndroidConfiguration
        Generate-ConfigurationFiles
        Test-FinalVerification
        
        Write-Log "=== CONFIGURACION COMPLETADA EXITOSAMENTE ===" "SUCCESS"
        Write-Log "" "INFO"
        Write-Log "Proximos pasos:" "INFO"
        Write-Log "1. Copiar .env.example a .env y configurar valores" "INFO"
        Write-Log "2. Ejecutar 'flutter run' para probar la aplicacion" "INFO"
        Write-Log "3. Usar 'scripts\build.ps1' para generar builds de produccion" "INFO"
        Write-Log "" "INFO"
        Write-Log "Log completo: $LogFile" "INFO"
        
    } catch {
        Write-Log "=== CONFIGURACION FALLO ===" "ERROR"
        Write-Log "Error: $($_.Exception.Message)" "ERROR"
        Write-Log "Log completo: $LogFile" "ERROR"
        exit 1
    }
}

# Ejecutar script principal
Main