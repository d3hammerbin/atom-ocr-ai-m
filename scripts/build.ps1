# ATOM OCR AI - Script de Build
# Automatiza el proceso de compilación para diferentes plataformas

param(
    [Parameter(Mandatory=$false)]
    [ValidateSet("debug", "release", "profile")]
    [string]$BuildMode = "release",
    
    [Parameter(Mandatory=$false)]
    [ValidateSet("android", "ios", "windows", "all")]
    [string]$Platform = "android",
    
    [Parameter(Mandatory=$false)]
    [switch]$Clean,
    
    [Parameter(Mandatory=$false)]
    [switch]$SkipTests,
    
    [Parameter(Mandatory=$false)]
    [string]$OutputDir = "build\\outputs"
)

# Configuración
$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$BuildTimestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$LogFile = "$ProjectRoot\\logs\\build_$BuildTimestamp.log"

# Crear directorio de logs si no existe
if (!(Test-Path "$ProjectRoot\\logs")) {
    New-Item -ItemType Directory -Path "$ProjectRoot\\logs" -Force | Out-Null
}

# Función para logging
function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $LogEntry = "[$Timestamp] [$Level] $Message"
    Write-Host $LogEntry
    Add-Content -Path $LogFile -Value $LogEntry
}

# Función para ejecutar comandos con logging
function Invoke-Command-WithLog {
    param([string]$Command, [string]$Description)
    Write-Log "Ejecutando: $Description" "INFO"
    Write-Log "Comando: $Command" "DEBUG"
    
    try {
        Invoke-Expression $Command
        if ($LASTEXITCODE -ne 0) {
            throw "El comando falló con código de salida: $LASTEXITCODE"
        }
        Write-Log "Completado: $Description" "SUCCESS"
    } catch {
        Write-Log "Error en: $Description - $($_.Exception.Message)" "ERROR"
        throw
    }
}

# Función para verificar prerrequisitos
function Test-Prerequisites {
    Write-Log "Verificando prerrequisitos..." "INFO"
    
    # Verificar Flutter
    try {
        $flutterVersion = flutter --version 2>&1 | Select-String "Flutter" | Select-Object -First 1
        Write-Log "Flutter encontrado: $flutterVersion" "INFO"
    } catch {
        Write-Log "Flutter no encontrado. Instalar Flutter SDK." "ERROR"
        throw "Flutter SDK requerido"
    }
    
    # Verificar dependencias del proyecto
    if (!(Test-Path "$ProjectRoot\\pubspec.yaml")) {
        throw "pubspec.yaml no encontrado en $ProjectRoot"
    }
    
    # Verificar assets críticos
    $criticalAssets = @(
        "assets\\tessdata",
        "assets\\templates"
    )
    
    foreach ($asset in $criticalAssets) {
        if (!(Test-Path "$ProjectRoot\\$asset")) {
            Write-Log "Asset crítico no encontrado: $asset" "WARNING"
        }
    }
}

# Función para limpiar build anterior
function Clear-BuildArtifacts {
    if ($Clean) {
        Write-Log "Limpiando artifacts de build anteriores..." "INFO"
        
        $cleanDirs = @("build", ".dart_tool\\build")
        foreach ($dir in $cleanDirs) {
            $fullPath = "$ProjectRoot\\$dir"
            if (Test-Path $fullPath) {
                Remove-Item -Recurse -Force $fullPath
                Write-Log "Eliminado: $dir" "INFO"
            }
        }
        
        Invoke-Command-WithLog "flutter clean" "Flutter clean"
    }
}

# Función para instalar dependencias
function Install-Dependencies {
    Write-Log "Instalando dependencias..." "INFO"
    
    Set-Location $ProjectRoot
    Invoke-Command-WithLog "flutter pub get" "Obtener dependencias de Flutter"
    
    # Verificar dependencias críticas
    $pubspecContent = Get-Content "pubspec.yaml" -Raw
    $criticalDeps = @("sqflite_sqlcipher", "local_auth", "camera", "google_mlkit_text_recognition")
    
    foreach ($dep in $criticalDeps) {
        if ($pubspecContent -notmatch $dep) {
            Write-Log "Dependencia crítica no encontrada: $dep" "WARNING"
        }
    }
}

# Función para ejecutar tests
function Invoke-Tests {
    if (!$SkipTests) {
        Write-Log "Ejecutando tests..." "INFO"
        
        try {
            Invoke-Command-WithLog "flutter test --coverage" "Tests unitarios"
            
            # Generar reporte de cobertura si existe lcov
            if (Get-Command "genhtml" -ErrorAction SilentlyContinue) {
                Invoke-Command-WithLog "genhtml coverage/lcov.info -o coverage/html" "Reporte de cobertura"
                Write-Log "Reporte de cobertura generado en: coverage/html/index.html" "INFO"
            }
        } catch {
            Write-Log "Tests fallaron, continuando con build..." "WARNING"
        }
    } else {
        Write-Log "Tests omitidos por parámetro --SkipTests" "INFO"
    }
}

# Función para build Android
function Build-Android {
    Write-Log "Iniciando build para Android ($BuildMode)..." "INFO"
    
    $buildCommand = "flutter build apk --$BuildMode"
    if ($BuildMode -eq "release") {
        $buildCommand += " --obfuscate --split-debug-info=build/app/outputs/symbols"
    }
    
    Invoke-Command-WithLog $buildCommand "Build Android APK"
    
    # Copiar APK al directorio de salida
    $apkSource = "build\\app\\outputs\\flutter-apk\\app-$BuildMode.apk"
    $apkDest = "$OutputDir\\android\\atom-ocr-ai-$BuildMode-$BuildTimestamp.apk"
    
    if (Test-Path $apkSource) {
        New-Item -ItemType Directory -Path (Split-Path $apkDest) -Force | Out-Null
        Copy-Item $apkSource $apkDest
        Write-Log "APK copiado a: $apkDest" "SUCCESS"
        
        # Información del APK
        $apkSize = (Get-Item $apkDest).Length / 1MB
        Write-Log "Tamaño del APK: $([math]::Round($apkSize, 2)) MB" "INFO"
    }
}

# Función para build iOS
function Build-iOS {
    Write-Log "Iniciando build para iOS ($BuildMode)..." "INFO"
    
    if ($env:OS -eq "Windows_NT") {
        Write-Log "Build de iOS no soportado en Windows" "WARNING"
        return
    }
    
    $buildCommand = "flutter build ios --$BuildMode"
    if ($BuildMode -eq "release") {
        $buildCommand += " --obfuscate --split-debug-info=build/ios/symbols"
    }
    
    Invoke-Command-WithLog $buildCommand "Build iOS"
    Write-Log "Build iOS completado. Usar Xcode para archivar y distribuir." "INFO"
}

# Función para build Windows
function Build-Windows {
    Write-Log "Iniciando build para Windows ($BuildMode)..." "INFO"
    
    $buildCommand = "flutter build windows --$BuildMode"
    Invoke-Command-WithLog $buildCommand "Build Windows"
    
    # Crear paquete distribuible
    $windowsBuildDir = "build\\windows\\runner\\Release"
    $packageDest = "$OutputDir\\windows\\atom-ocr-ai-windows-$BuildMode-$BuildTimestamp"
    
    if (Test-Path $windowsBuildDir) {
        New-Item -ItemType Directory -Path $packageDest -Force | Out-Null
        Copy-Item -Recurse "$windowsBuildDir\\*" $packageDest
        Write-Log "Paquete Windows creado en: $packageDest" "SUCCESS"
    }
}

# Función para generar checksums
function Generate-Checksums {
    Write-Log "Generando checksums..." "INFO"
    
    $outputFiles = Get-ChildItem -Recurse $OutputDir -File
    $checksumFile = "$OutputDir\\checksums_$BuildTimestamp.txt"
    
    foreach ($file in $outputFiles) {
        $hash = Get-FileHash $file.FullName -Algorithm SHA256
        $relativePath = $file.FullName.Replace("$ProjectRoot\\", "")
        Add-Content -Path $checksumFile -Value "$($hash.Hash)  $relativePath"
    }
    
    Write-Log "Checksums generados en: $checksumFile" "INFO"
}

# Función principal
function Main {
    try {
        Write-Log "=== ATOM OCR AI - Build Script ===" "INFO"
        Write-Log "Modo: $BuildMode, Plataforma: $Platform" "INFO"
        Write-Log "Directorio del proyecto: $ProjectRoot" "INFO"
        Write-Log "Directorio de salida: $OutputDir" "INFO"
        
        # Crear directorio de salida
        New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
        
        # Ejecutar pasos del build
        Test-Prerequisites
        Clear-BuildArtifacts
        Install-Dependencies
        Invoke-Tests
        
        # Build según plataforma
        switch ($Platform) {
            "android" { Build-Android }
            "ios" { Build-iOS }
            "windows" { Build-Windows }
            "all" {
                Build-Android
                Build-iOS
                Build-Windows
            }
        }
        
        Generate-Checksums
        
        Write-Log "=== BUILD COMPLETADO EXITOSAMENTE ===" "SUCCESS"
        Write-Log "Tiempo total: $((Get-Date) - (Get-Date $BuildTimestamp))" "INFO"
        Write-Log "Log completo: $LogFile" "INFO"
        
    } catch {
        Write-Log "=== BUILD FALLÓ ===" "ERROR"
        Write-Log "Error: $($_.Exception.Message)" "ERROR"
        Write-Log "Log completo: $LogFile" "ERROR"
        exit 1
    }
}

# Ejecutar script principal
Main