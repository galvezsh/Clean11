<#
.SYNOPSIS
  ==============================================================================================================
   Clean11.ps1  ·  Versión 1.1  ·  2026-10-26
   Limpieza y ajuste de Windows 11 IoT Enterprise LTSC 2024
   Ayuda completa:  Get-Help .\Clean11.ps1 -Full
  ==============================================================================================================
  Deshabilita servicios y tareas innecesarios, elimina apps preinstaladas, IA, Edge/WebView2 y telemetría,
  ajusta la apariencia de Windows y limpia restos. Por defecto SOLO SIMULA.

.DESCRIPTION
  QUÉ HACE (bloques; los marcados con * se aplican por defecto, el resto solo con -Blocks):
    * Keep             Garantiza DNIe/tarjeta inteligente, punto de acceso y Windows Hello (huella y cara).
    * Telemetry        Telemetría, diagnóstico, informes de errores, sugerencias y anuncios.
    * AI               Recall, Click to Do, Copilot y modelos de IA locales (Phi Silica, WorkloadsSessionHost).
    * OEM              Servicios de telemetría/diagnóstico de HP e Intel, HP One Agent, apps de HP e Intel Arc.
      OEMDrivers       Paquetes de driver de HP que instalan esos servicios (no reversible).
    * EdgeRemoval      Desinstala Edge y Edge Update e impide que Edge se reinstale.
    * WebView2Removal  Desinstala WebView2 Runtime.
      BlockWebView2Reinstall  Impide que otras apps reinstalen WebView2.
    * Secondary        Mapas, ubicación, Xbox, telefonía/SMS, compartir carpetas, sincronización, funciones
                       entre dispositivos (Phone Link, "Continuar en este PC"), lápiz.
    * Printing         Cola de impresión y escáner (deja de funcionar "Imprimir a PDF").
    * Apps             Paint, Steps Recorder, IE, Windows Media Player, escritura a mano, voz en inglés, ISE…
    * Performance      SysMain, Windows Search (indexador) y reproducción automática.
    * Shell            Tema oscuro, énfasis automático, búsqueda como icono, barra que se oculta, Explorador.
    * Cleanup          Restos de apps eliminadas, telemetría, caché de Windows Update y temporales (no reversible).
      VBScript         Quita VBScript.
    * SvcHostGrouping  Agrupa servicios en menos procesos svchost.
      Defender         Directivas y tareas de Defender (los servicios se desactivan a mano en modo seguro).

  CÓMO FUNCIONA:
    - Sin -Apply solo simula: muestra una tabla con el estado actual y lo que cambiaría.
    - Idempotente: se puede ejecutar las veces que se quiera; lo ya correcto se marca "Ya correcto" y lo que
      no existe en el equipo se omite sin error. Tras actualizaciones de Windows, basta con volver a lanzarlo.
    - Los servicios de la lista Protected nunca se deshabilitan (DNIe, punto de acceso, Hello, Escritorio
      remoto, teclado/touchpad, firewall, Windows Update, audio, Bluetooth, Wi-Fi, teclas Fn…).
    - Con -Apply: crea un punto de restauración, guarda el estado previo en
      %USERPROFILE%\Clean11\backups\<fecha>\state.json y registra todo en %USERPROFILE%\Clean11\logs.
    - -Restore no puede devolver: carpetas borradas (Cleanup), paquetes de drivers (OEMDrivers) ni apps y
      programas desinstalados (se reinstalan con winget).

  CÓMO AMPLIARLO:
    - Añadir o quitar elementos: editar los bloques de $Config (región CONFIGURACIÓN). Leyenda de tipos al inicio.
    - Nuevo tipo de elemento: crear su función Invoke-<Tipo>Items en el MOTOR y llamarla en el bucle principal.

.PARAMETER Blocks
  Bloques a procesar (separados por comas). Sin él, se usan los bloques por defecto. 'Keep' siempre se incluye.

.PARAMETER Apply
  Aplica los cambios. Requiere administrador (sudo). Sin este parámetro el script solo simula.

.PARAMETER SkipRestorePoint
  Con -Apply, no crea punto de restauración (por defecto, si no puede crearlo, se detiene).

.PARAMETER List
  Muestra los bloques disponibles, si se aplican por defecto y su descripción.

.PARAMETER Measure
  Muestra procesos, procesos svchost, servicios en ejecución y RAM en uso.

.PARAMETER Restore
  Ruta a un state.json de backups\: devuelve servicios, registro, tareas, inicio, características y capacidades
  al estado previo de esa ejecución. Requiere administrador.

.EXAMPLE
  .\Clean11.ps1 -List
  Lista los bloques.

.EXAMPLE
  .\Clean11.ps1
  Simulación de los bloques por defecto (no cambia nada). Con -Blocks Telemetry,AI simula solo esos.

.EXAMPLE
  sudo powershell -NoProfile -ExecutionPolicy Bypass -File .\Clean11.ps1 -Apply
  Aplica los bloques por defecto. Con -Blocks OEMDrivers, -Blocks Defender, etc. aplica solo los indicados.

.EXAMPLE
  sudo powershell -NoProfile -ExecutionPolicy Bypass -File .\Clean11.ps1 -Restore "$env:USERPROFILE\Clean11\backups\<fecha>\state.json"
  Revierte una ejecución.

.EXAMPLE
  .\Clean11.ps1 -Measure
  Mide el estado actual (útil antes y después de reiniciar).

.NOTES
  Versión 1.1 (2026-10-26): apto para otros equipos con Windows 11 LTSC: no toca lápiz/escritura a mano si hay
                            pantalla táctil, ni datos móviles si hay módem, ni componentes de inglés si se usa
                            ese idioma; ordenación robusta de versiones de Edge; rechaza PowerShell 7.
  Versión 1.0 (2026-10-26): primera versión completa.
  Requisitos: Windows PowerShell 5.1, sudo de Windows o consola de administrador. winget es opcional (sin él
  se omiten las desinstalaciones de programas). Guardar en UTF-8 con BOM.
  En otro equipo: lanzar primero la simulación y revisar la tabla; los bloques reflejan las decisiones del autor
  (sin impresora, sin compartir carpetas, Edge fuera…) y se pueden desactivar con -Blocks o Default.
  Ajustes que el script no hace: el navegador predeterminado, Defender en modo seguro (ver README) y, en
  algunos HP, reactivar HPSysInfoCap (teclas como silenciar el micrófono) tras aplicar el bloque OEM.
#>
[CmdletBinding(DefaultParameterSetName = 'Run')]
param(
    [Parameter(ParameterSetName = 'Run')][string[]]$Blocks,
    [Parameter(ParameterSetName = 'Run')][switch]$Apply,
    [Parameter(ParameterSetName = 'Run')][switch]$SkipRestorePoint,
    [Parameter(ParameterSetName = 'List')][switch]$List,
    [Parameter(ParameterSetName = 'Measure')][switch]$Measure,
    [Parameter(ParameterSetName = 'Restore')][string]$Restore
)

#region ======================== CONFIGURACIÓN ========================
# Cada bloque se aplica si se pide con -Blocks o, sin -Blocks, si tiene Default = $true. 'Keep' se aplica siempre.
#
# Tipos de elemento:
#   Services     @{ Name; Start = 'Disabled'|'Manual'|'Automatic'; UserService = $true (plantilla por usuario + instancias); Why }
#   Tasks        @{ Path; Name }                       comodines * en Path y Name
#   Registry     @{ Path; Name; Value; Type = 'DWord'|'String' }
#                @{ Path; Name; Index; Value; Type = 'BinaryByte' }   cambia un byte de un valor binario existente
#   RunEntries   @{ Path; Name }                       entradas de inicio a eliminar, admite *
#   Capabilities 'Prefijo~~~' o @{ Name = 'Prefijo~~~'; ... }   Remove-WindowsCapability, admite *
#   Features     'NombreCaracterística'                Disable-WindowsOptionalFeature
#   Appx         @{ Name; System = $true }             admite *; System = paquete no removible (usa EndOfLife)
#   Win32        @{ Name }                             desinstalación con winget por nombre exacto
#   Paths        @{ Path; Contents; OlderThanDays; OnlyIfEmpty; UnlessExists = @(rutas); StopService; Why }
#                carpetas a borrar (o vaciar con Contents = $true). Admite %VARIABLES%. NO se puede revertir.
#   DriverPackages 'original.inf'                      quita del almacén de drivers el paquete y lo que instala. NO se puede revertir.
#   Special      'Defender' | 'EdgeRemoval'            lógica propia (ver región correspondiente del motor)
#
# Condiciones opcionales (Services, Tasks y Capabilities) para usar el script en otros equipos:
#   UnlessHardware = 'Touch' | 'WWAN'   no se toca si hay pantalla táctil/lápiz o módem de datos móviles
#   UnlessLanguage = 'en-US'            no se toca si ese idioma es de Windows o del usuario
$Config = @{
    # Nunca se deshabilitan, aunque aparezcan en algún bloque. El bloque Keep además fuerza su estado.
    Protected = @(
        # DNI electrónico / tarjetas inteligentes / certificados
        'SCardSvr', 'ScDeviceEnum', 'CertPropSvc', 'SCPolicySvc', 'KeyIso', 'CryptSvc', 'SEMgrSvc'
        # Punto de acceso móvil y Wi-Fi
        'icssvc', 'SharedAccess', 'WlanSvc', 'RmSvc', 'WFDSConMgrSvc', 'Wcmsvc', 'NcbService', 'DusmSvc'
        # Windows Hello: huella, cara (cámara IR) y PIN
        'WbioSrvc', 'NgcSvc', 'NgcCtnrSvc', 'FrameServer', 'FrameServerMonitor', 'NaturalAuthentication', 'CredentialEnrollmentManagerUserSvc'
        # Entrada (teclado, touchpad) y sensores de presencia/luz
        'TextInputManagementService', 'hidserv', 'SensorService', 'OffloadItemService'
        # Base del sistema, seguridad y actualizaciones
        'mpssvc', 'BFE', 'wuauserv', 'UsoSvc', 'BITS', 'TrustedInstaller', 'TokenBroker', 'camsvc', 'AppXSvc', 'StateRepository'
        'WpnService', 'WpnUserService', 'cbdhsvc', 'Audiosrv', 'AudioEndpointBuilder', 'bthserv', 'BTAGService', 'BthAvctpSvc'
        'HvHost', 'BDESVC', 'wscsvc', 'SecurityHealthService'
        # Escritorio remoto entrante (uso ocasional)
        'TermService', 'SessionEnv', 'UmRdpService'
        # OEM imprescindibles (teclas Fn, energía/temperatura, audio, pantalla)
        'HotKeyServiceUWP', 'ipfsvc', 'IntelAudioService', 'IntelDisplayUMService', 'RtkAudioUniversalService', 'DtsApo4Service', 'SFUService', 'LanWlanWwanSwitchingServiceUWP'
    )

    Blocks = @(
        @{
            Id = 'Keep'; Default = $true
            Description = 'Garantiza tarjeta inteligente (DNIe), punto de acceso y biometría operativos'
            Services = @(
                @{ Name = 'SCardSvr';     Start = 'Manual';    Why = 'Lector de tarjetas inteligentes (DNIe)' }
                @{ Name = 'ScDeviceEnum'; Start = 'Manual';    Why = 'Enumeración de lectores de tarjetas' }
                @{ Name = 'CertPropSvc';  Start = 'Manual';    Why = 'Propagación de certificados de la tarjeta' }
                @{ Name = 'icssvc';       Start = 'Manual';    Why = 'Punto de acceso móvil' }
                @{ Name = 'WbioSrvc';     Start = 'Automatic'; Why = 'Huella y reconocimiento facial' }
            )
        }

        @{
            Id = 'Telemetry'; Default = $true
            Description = 'Telemetría, diagnóstico, informes de errores, sugerencias y anuncios'
            Services = @(
                @{ Name = 'DiagTrack';          Start = 'Disabled'; Why = 'Telemetría' }
                @{ Name = 'dmwappushservice';   Start = 'Disabled'; Why = 'Enrutador de mensajes push de telemetría' }
                @{ Name = 'diagsvc';            Start = 'Disabled'; Why = 'Ejecución de diagnósticos' }
                @{ Name = 'DPS';                Start = 'Disabled'; Why = 'Directivas de diagnóstico' }
                @{ Name = 'WdiServiceHost';     Start = 'Disabled'; Why = 'Host de diagnóstico' }
                @{ Name = 'WdiSystemHost';      Start = 'Disabled'; Why = 'Host de diagnóstico' }
                @{ Name = 'TroubleshootingSvc'; Start = 'Disabled'; Why = 'Solución de problemas recomendada' }
                @{ Name = 'WerSvc';             Start = 'Disabled'; Why = 'Informe de errores' }
                @{ Name = 'wercplsupport';      Start = 'Disabled'; Why = 'Panel de informes de errores' }
                @{ Name = 'InventorySvc';       Start = 'Disabled'; Why = 'Inventario de compatibilidad' }
                @{ Name = 'PcaSvc';             Start = 'Disabled'; Why = 'Asistente de compatibilidad de programas' }
                @{ Name = 'whesvc';             Start = 'Disabled'; Why = 'Estado y experiencias optimizadas' }
            )
            Tasks = @(
                @{ Path = '\Microsoft\Windows\Application Experience\'; Name = 'MareBackup' }
                @{ Path = '\Microsoft\Windows\Application Experience\'; Name = 'Microsoft Compatibility Appraiser*' }
                @{ Path = '\Microsoft\Windows\Application Experience\'; Name = 'PcaPatchDbTask' }
                @{ Path = '\Microsoft\Windows\Application Experience\'; Name = 'StartupAppTask' }
                @{ Path = '\Microsoft\Windows\Customer Experience Improvement Program\'; Name = '*' }
                @{ Path = '\Microsoft\Windows\DiskDiagnostic\'; Name = 'Microsoft-Windows-DiskDiagnosticDataCollector' }
                @{ Path = '\Microsoft\Windows\Feedback\Siuf\'; Name = '*' }
                @{ Path = '\Microsoft\Windows\Flighting\FeatureConfig\'; Name = 'BootstrapUsageDataReporting' }
                @{ Path = '\Microsoft\Windows\Flighting\FeatureConfig\'; Name = 'UsageDataFlushing' }
                @{ Path = '\Microsoft\Windows\Flighting\FeatureConfig\'; Name = 'UsageDataReporting' }
                @{ Path = '\Microsoft\Windows\PI\'; Name = 'Sqm-Tasks' }
                @{ Path = '\Microsoft\Windows\Sustainability\'; Name = 'SustainabilityTelemetry' }
                @{ Path = '\Microsoft\Windows\UsageAndQualityInsights\'; Name = '*' }
                @{ Path = '\Microsoft\Windows\Windows Error Reporting\'; Name = 'QueueReporting' }
                @{ Path = '\Microsoft\Windows\PerformanceTrace\'; Name = '*' }
                @{ Path = '\Microsoft\Windows\Power Efficiency Diagnostics\'; Name = 'AnalyzeSystem' }
                @{ Path = '\Microsoft\Windows\Device Information\'; Name = '*' }
                @{ Path = '\Microsoft\Windows\Diagnosis\'; Name = 'RecommendedTroubleshootingScanner' }
                @{ Path = '\SoftLanding\*'; Name = '*' }
            )
            Registry = @(
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'; Name = 'AllowTelemetry'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'; Name = 'AllowDeviceNameInTelemetry'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'; Name = 'DoNotShowFeedbackNotifications'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection'; Name = 'AllowTelemetry'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Error Reporting'; Name = 'Disabled'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Name = 'EnableActivityFeed'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Name = 'PublishUserActivities'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Name = 'UploadUserActivities'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'; Name = 'DisableWindowsConsumerFeatures'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'; Name = 'DisableSoftLanding'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo'; Name = 'DisabledByGroupPolicy'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Siuf\Rules'; Name = 'NumberOfSIUFInPeriod'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'ContentDeliveryAllowed'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'OemPreInstalledAppsEnabled'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'PreInstalledAppsEnabled'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SilentInstalledAppsEnabled'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SystemPaneSuggestionsEnabled'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SoftLandingEnabled'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SubscribedContent-310093Enabled'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SubscribedContent-338388Enabled'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SubscribedContent-338389Enabled'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SubscribedContent-353694Enabled'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SubscribedContent-353696Enabled'; Value = 0; Type = 'DWord' }
            )
        }

        @{
            Id = 'AI'; Default = $true
            Description = 'Recall, Click to Do, Copilot y modelos de IA locales (Phi Silica, WorkloadsSessionHost)'
            Services = @(
                @{ Name = 'WSAIFabricSvc'; Start = 'Disabled'; Why = 'Host de componentes de IA de Windows' }
            )
            Tasks = @(
                @{ Path = '\Microsoft\Windows\WindowsAI\*'; Name = '*' }
            )
            Registry = @(
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; Name = 'DisableAIDataAnalysis'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; Name = 'AllowRecallEnablement'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; Name = 'DisableClickToDo'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Policies\Microsoft\Windows\WindowsAI'; Name = 'DisableAIDataAnalysis'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Policies\Microsoft\Windows\WindowsAI'; Name = 'DisableClickToDo'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot'; Name = 'TurnOffWindowsCopilot'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot'; Name = 'TurnOffWindowsCopilot'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\WindowsNotepad'; Name = 'DisableAIFeatures'; Value = 1; Type = 'DWord' }
            )
            Features = @('Recall')
            Appx = @(
                @{ Name = 'WindowsWorkload.*' }
                @{ Name = '*Copilot*' }
                @{ Name = 'Microsoft.MicrosoftOfficeHub' }
                @{ Name = 'MicrosoftWindows.Client.CoreAI'; System = $true }
                @{ Name = 'MicrosoftWindows.Client.AIX';    System = $true }
            )
        }

        @{
            Id = 'OEM'; Default = $true
            Description = 'Telemetría y utilidades de HP e Intel (se omite lo que no exista)'
            Services = @(
                @{ Name = 'HpTouchpointAnalyticsService'; Start = 'Disabled'; Why = 'HP Insights Analytics' }
                @{ Name = 'HPAudioAnalytics';             Start = 'Disabled'; Why = 'HP Audio Analytics' }
                @{ Name = 'hpsvcsscan';                   Start = 'Disabled'; Why = 'HP Services Scan' }
                @{ Name = 'HPDiagsCap';                   Start = 'Disabled'; Why = 'HP Diagnostics HSA' }
                @{ Name = 'HPSysInfoCap';                 Start = 'Disabled'; Why = 'HP System Info HSA (~235 MB)' }
                @{ Name = 'HPAppHelperCap';               Start = 'Disabled'; Why = 'HP App Helper HSA' }
                @{ Name = 'HPNetworkCap';                 Start = 'Disabled'; Why = 'HP Network HSA' }
                @{ Name = 'hp-one-agent-service';         Start = 'Disabled'; Why = 'HP One Agent' }
                @{ Name = 'HPPrintScanDoctorService';     Start = 'Disabled'; Why = 'HP Print and Scan Doctor' }
                @{ Name = 'HPOmenCap';                    Start = 'Disabled'; Why = 'HP Omen HSA' }
                @{ Name = 'dptftcs';                      Start = 'Disabled'; Why = 'Telemetría Intel Dynamic Tuning' }
                @{ Name = 'IGSDSserviceIntegrated';       Start = 'Disabled'; Why = 'Intel Shader Distributor (juegos)' }
                @{ Name = 'WMIRegistrationService';       Start = 'Disabled'; Why = 'Proveedor WMI de Intel ME' }
                @{ Name = 'IntelGraphicsSoftwareService'; Start = 'Disabled'; Why = 'Servicio del panel Intel Graphics Software' }
                @{ Name = 'jhi_service';                  Start = 'Disabled'; Why = 'Intel Dynamic Application Loader' }
                @{ Name = 'Intel(R) TPM Provisioning Service'; Start = 'Disabled'; Why = 'Aprovisionamiento TPM Intel' }
            )
            Tasks = @(
                @{ Path = '\'; Name = 'HPOneAgentRepairTask' }
                @{ Path = '\HP\*'; Name = '*' }
            )
            Appx = @(
                @{ Name = 'AD2F1837.*' }
                @{ Name = 'AppUp.IntelArcSoftware' }
                @{ Name = 'AppUp.IntelGraphicsExperience' }
            )
            Win32 = @(
                @{ Name = 'HP One Agent' }
                @{ Name = 'HP Wolf Security' }
                @{ Name = 'HP Support Assistant' }
            )
        }

        @{
            # Los servicios HSA de HP los instala un paquete de driver de tipo "componente de software" y al menos
            # HPSysInfoCap ha vuelto a ponerse en automático tras deshabilitarlo. Quitar el paquete los elimina del todo.
            # No toca teclas Fn/audio (hpqkbsoftwarecompnent.inf) ni actualizaciones de firmware (hpsfuservice.inf).
            Id = 'OEMDrivers'; Default = $false
            Description = 'Quita los paquetes de driver de HP que instalan los servicios de telemetría y diagnóstico (no reversible)'
            DriverPackages = @(
                'hpcustomcapcomp.inf'    # HP System Info / App Helper / Diagnostics / Network HSA
                'hpanalyticscomp.inf'    # HP Insights Analytics (Touchpoint)
                'hpsvcsscancomp.inf'     # HP Services Scan
            )
        }

        @{
            Id = 'EdgeRemoval'; Default = $true
            Description = 'Desinstala Microsoft Edge y Edge Update e impide que Edge vuelva (WebView2 se queda, sin actualización automática)'
            Special = 'EdgeRemoval'; Products = @('Edge', 'EdgeUpdate')
            Services = @(
                @{ Name = 'edgeupdate';                    Start = 'Disabled'; Why = 'Edge Update' }
                @{ Name = 'edgeupdatem';                   Start = 'Disabled'; Why = 'Edge Update' }
                @{ Name = 'MicrosoftEdgeElevationService'; Start = 'Disabled'; Why = 'Elevación de Edge' }
            )
            Tasks = @(
                @{ Path = '\'; Name = 'MicrosoftEdgeUpdateTask*' }
            )
            Registry = @(
                @{ Path = 'HKLM:\SOFTWARE\Microsoft\EdgeUpdate'; Name = 'DoNotUpdateToEdgeWithChromium'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\EdgeUpdate'; Name = 'Install{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\EdgeUpdate'; Name = 'CreateDesktopShortcutDefault'; Value = 0; Type = 'DWord' }
            )
            RunEntries = @(
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; Name = 'MicrosoftEdgeAutoLaunch_*' }
            )
            Appx = @(
                @{ Name = 'Microsoft.MicrosoftEdge.Stable' }
            )
        }

        @{
            Id = 'WebView2Removal'; Default = $true
            Description = 'Desinstala WebView2 Runtime (la búsqueda del menú Inicio funciona sin él y ahorra ~300 MB)'
            Special = 'EdgeRemoval'; Products = @('WebView2')
        }

        @{
            Id = 'BlockWebView2Reinstall'; Default = $false
            Description = 'Bloquea la reinstalación de WebView2 (rompe instaladores que lo requieren, p. ej. Visual Studio Installer)'
            Registry = @(
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\EdgeUpdate'; Name = 'Install{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}'; Value = 0; Type = 'DWord' }
            )
        }

        @{
            Id = 'Secondary'; Default = $true
            Description = 'Mapas, ubicación, Xbox, telefonía/WWAN, red y uso compartido, empresa, sincronización, entre dispositivos'
            Services = @(
                # Mapas y ubicación
                @{ Name = 'MapsBroker';      Start = 'Disabled'; Why = 'Mapas sin conexión' }
                @{ Name = 'lfsvc';           Start = 'Disabled'; Why = 'Geolocalización' }
                # Xbox y juegos
                @{ Name = 'XblAuthManager';  Start = 'Disabled'; Why = 'Xbox Live' }
                @{ Name = 'XblGameSave';     Start = 'Disabled'; Why = 'Xbox Live' }
                @{ Name = 'XboxNetApiSvc';   Start = 'Disabled'; Why = 'Xbox Live' }
                @{ Name = 'XboxGipSvc';      Start = 'Disabled'; Why = 'Accesorios Xbox' }
                @{ Name = 'GameInputSvc';    Start = 'Disabled'; Why = 'GameInput' }
                @{ Name = 'BcastDVRUserService'; Start = 'Disabled'; UserService = $true; Why = 'Game DVR' }
                # Telefonía, SMS, WWAN (no hay módem)
                @{ Name = 'WwanSvc';         Start = 'Disabled'; UnlessHardware = 'WWAN'; Why = 'Banda ancha móvil (solo si no hay módem)' }
                @{ Name = 'PhoneSvc';        Start = 'Disabled'; Why = 'Telefonía' }
                @{ Name = 'TapiSrv';         Start = 'Disabled'; Why = 'Telefonía TAPI' }
                @{ Name = 'SmsRouter';       Start = 'Disabled'; Why = 'SMS' }
                @{ Name = 'MessagingService'; Start = 'Disabled'; UserService = $true; Why = 'Mensajería SMS' }
                @{ Name = 'autotimesvc';     Start = 'Disabled'; UnlessHardware = 'WWAN'; Why = 'Hora de la red móvil' }
                @{ Name = 'WalletService';   Start = 'Disabled'; Why = 'Cartera' }
                # Red: descubrimiento y compartir carpetas (el cliente SMB sigue funcionando)
                @{ Name = 'LanmanServer';    Start = 'Disabled'; Why = 'Compartir carpetas de este equipo' }
                @{ Name = 'lmhosts';         Start = 'Disabled'; Why = 'NetBIOS' }
                @{ Name = 'SSDPSRV';         Start = 'Disabled'; Why = 'Descubrimiento SSDP' }
                @{ Name = 'upnphost';        Start = 'Disabled'; Why = 'Host UPnP' }
                @{ Name = 'fdPHost';         Start = 'Disabled'; Why = 'Detección de funciones' }
                @{ Name = 'FDResPub';        Start = 'Disabled'; Why = 'Publicación de recursos' }
                @{ Name = 'NcdAutoSetup';    Start = 'Disabled'; Why = 'Configuración auto de dispositivos de red' }
                @{ Name = 'TrkWks';          Start = 'Disabled'; Why = 'Seguimiento de vínculos' }
                @{ Name = 'iphlpsvc';        Start = 'Manual';   Why = 'IPv6/portproxy: Manual para WSL2' }
                @{ Name = 'PeerDistSvc';     Start = 'Disabled'; Why = 'BranchCache' }
                # Empresa / administración remota (Escritorio remoto NO se toca: está en Protected)
                @{ Name = 'Netlogon';        Start = 'Disabled'; Why = 'Dominio (equipo en WORKGROUP)' }
                @{ Name = 'CscService';      Start = 'Disabled'; Why = 'Archivos sin conexión' }
                @{ Name = 'workfolderssvc';  Start = 'Disabled'; Why = 'Carpetas de trabajo' }
                @{ Name = 'MSiSCSI';         Start = 'Disabled'; Why = 'iSCSI' }
                @{ Name = 'Wecsvc';          Start = 'Disabled'; Why = 'Recopilador de eventos' }
                @{ Name = 'WinRM';           Start = 'Disabled'; Why = 'Administración remota' }
                @{ Name = 'RemoteRegistry';  Start = 'Disabled'; Why = 'Registro remoto' }
                @{ Name = 'RasAuto';         Start = 'Disabled'; Why = 'Marcado automático' }
                @{ Name = 'RetailDemo';      Start = 'Disabled'; Why = 'Modo demo de tienda' }
                @{ Name = 'wisvc';           Start = 'Disabled'; Why = 'Windows Insider' }
                @{ Name = 'WpcMonSvc';       Start = 'Disabled'; Why = 'Control parental' }
                @{ Name = 'WMPNetworkSvc';   Start = 'Disabled'; Why = 'Compartir multimedia de WMP' }
                @{ Name = 'StorSvc';         Start = 'Manual';   Why = 'Almacenamiento (WinUtil)' }
                # Correo/contactos y dispositivos conectados (Phone Link, uso compartido cercano, "Dispositivos móviles")
                @{ Name = 'PimIndexMaintenanceSvc'; Start = 'Disabled'; UserService = $true; Why = 'Índice de contactos' }
                @{ Name = 'UnistoreSvc';     Start = 'Disabled'; UserService = $true; Why = 'Almacén de correo/contactos' }
                @{ Name = 'UserDataSvc';     Start = 'Disabled'; UserService = $true; Why = 'Acceso a datos de correo/contactos' }
                @{ Name = 'OneSyncSvc';      Start = 'Disabled'; UserService = $true; Why = 'Sincronización de correo' }
                @{ Name = 'CDPSvc';          Start = 'Disabled'; Why = 'Plataforma de dispositivos conectados' }
                @{ Name = 'CDPUserSvc';      Start = 'Disabled'; UserService = $true; Why = 'Plataforma de dispositivos conectados' }
                # Lápiz (no hay pantalla táctil ni lápiz)
                @{ Name = 'PenService';      Start = 'Disabled'; UserService = $true; UnlessHardware = 'Touch'; Why = 'Lápiz (solo si no hay pantalla táctil ni lápiz)' }
            )
            Tasks = @(
                @{ Path = '\Microsoft\Windows\Maps\'; Name = '*' }
                @{ Path = '\Microsoft\XblGameSave\'; Name = '*' }
                @{ Path = '\Microsoft\Windows\Work Folders\'; Name = '*' }
                @{ Path = '\Microsoft\Windows\RetailDemo\'; Name = '*' }
                @{ Path = '\Microsoft\Windows\Shell\'; Name = 'FamilySafety*' }
                @{ Path = '\Microsoft\Windows\Windows Media Sharing\'; Name = '*' }
                @{ Path = '\Microsoft\Windows\WwanSvc\'; Name = '*'; UnlessHardware = 'WWAN' }
                @{ Path = '\Microsoft\Windows\Management\Provisioning\'; Name = 'Cellular'; UnlessHardware = 'WWAN' }
                @{ Path = '\Microsoft\Windows\RemoteAssistance\'; Name = '*' }
                @{ Path = '\Microsoft\Windows\Location\'; Name = '*' }
                @{ Path = '\Microsoft\Windows\input\'; Name = '*Pen*'; UnlessHardware = 'Touch' }
            )
            Registry = @(
                @{ Path = 'HKCU:\System\GameConfigStore'; Name = 'GameDVR_Enabled'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR'; Name = 'AllowGameDVR'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors'; Name = 'DisableLocation'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Maps'; Name = 'AutoDownloadAndUpdateMapData'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Maps'; Name = 'AllowUntriggeredNetworkTrafficOnSettingsPage'; Value = 0; Type = 'DWord' }
                # Entre dispositivos: vinculación con el teléfono, "Continuar en este PC" (CrossDeviceResume), uso compartido cercano
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Name = 'EnableMmx'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Name = 'EnableCdp'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CrossDeviceResume\Configuration'; Name = 'IsResumeAllowed'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CrossDeviceResume\Configuration'; Name = 'IsOneDriveResumeAllowed'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CDP'; Name = 'CdpSessionUserAuthzPolicy'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CDP'; Name = 'RomeSdkChannelUserAuthzPolicy'; Value = 0; Type = 'DWord' }
            )
        }

        @{
            Id = 'Printing'; Default = $true
            Description = 'Cola de impresión y escáner (deja de funcionar "Imprimir a PDF")'
            Services = @(
                @{ Name = 'Spooler';                          Start = 'Disabled'; Why = 'Cola de impresión' }
                @{ Name = 'PrintNotify';                      Start = 'Disabled'; Why = 'Notificaciones de impresora' }
                @{ Name = 'PrintDeviceConfigurationService';  Start = 'Disabled'; Why = 'Configuración de impresoras' }
                @{ Name = 'PrintScanBrokerService';           Start = 'Disabled'; Why = 'Intermediario impresión/escaneo' }
                @{ Name = 'PrintWorkflowUserSvc';             Start = 'Disabled'; UserService = $true; Why = 'Flujo de impresión' }
                @{ Name = 'StiSvc';                           Start = 'Disabled'; Why = 'Escáneres (WIA)' }
                @{ Name = 'WiaRpc';                           Start = 'Disabled'; Why = 'Eventos de escáner' }
            )
            Tasks = @(
                @{ Path = '\Microsoft\Windows\Printing\'; Name = '*' }
            )
            Capabilities = @('Print.Management.Console~~~~')
            Features = @('Printing-Foundation-InternetPrinting-Client', 'Printing-PrintToPDFServices-Features')
        }

        @{
            Id = 'Apps'; Default = $true
            Description = 'Apps y componentes preinstalados de Windows LTSC que no se usan'
            Capabilities = @(
                'Microsoft.Windows.MSPaint~~~~'
                'App.StepsRecorder~~~~'
                'Browser.InternetExplorer~~~~'
                'Media.WindowsMediaPlayer~~~~'
                @{ Name = 'MathRecognizer~~~~';          UnlessHardware = 'Touch' }
                @{ Name = 'Language.Handwriting~~~*';    UnlessHardware = 'Touch' }
                # Componentes de inglés: no se quitan si el inglés es idioma de Windows o del usuario
                @{ Name = 'Language.Speech~~~en-US~';       UnlessLanguage = 'en-US' }
                @{ Name = 'Language.TextToSpeech~~~en-US~'; UnlessLanguage = 'en-US' }
                @{ Name = 'Language.OCR~~~en-US~';          UnlessLanguage = 'en-US' }
                'Microsoft.Windows.PowerShell.ISE~~~~'
                'Microsoft.Wallpapers.Extended~~~~'
                'OneCoreUAP.OneSync~~~~'
                'Microsoft.Windows.Wifi.Client.Broadcom.*'
                'Microsoft.Windows.Wifi.Client.Qualcomm.*'
                'Microsoft.Windows.Wifi.Client.Marvel.*'
                'Microsoft.Windows.Wifi.Client.Ralink.*'
                'Microsoft.Windows.Wifi.Client.Realtek.*'
                'Microsoft.Windows.Ethernet.Client.Vmware.*'
            )
            Features = @('WindowsMediaPlayer', 'MediaPlayback', 'WorkFolders-Client', 'SmbDirect')
            Appx = @(
                @{ Name = 'Microsoft.XboxGameCallableUI';              System = $true }
                @{ Name = 'Microsoft.Windows.ParentalControls';        System = $true }
                @{ Name = 'Microsoft.Windows.SecureAssessmentBrowser'; System = $true }
            )
        }

        @{
            Id = 'Performance'; Default = $true
            Description = 'SysMain (Superfetch), Windows Search (indexador), reproducción automática y características que no se usan'
            Services = @(
                @{ Name = 'SysMain';          Start = 'Disabled'; Why = 'Superfetch: precarga en RAM (poco útil con SSD NVMe y RAM de sobra)' }
                @{ Name = 'WSearch';          Start = 'Disabled'; Why = 'Indexador: la búsqueda de archivos será sin índice; Inicio sigue encontrando apps' }
                @{ Name = 'ShellHWDetection'; Start = 'Disabled'; Why = 'Reproducción automática al conectar USB/discos' }
            )
            Tasks = @(
                @{ Path = '\Microsoft\Windows\Shell\'; Name = 'IndexerAutomaticMaintenance' }
                @{ Path = '\Microsoft\Windows\Sysmain\'; Name = '*' }
            )
            Features = @('WCF-TCP-PortSharing45')
        }

        @{
            Id = 'Shell'; Default = $true
            Description = 'Explorador, barra de tareas, tema oscuro y color de énfasis automático'
            Registry = @(
                # Pedidos explícitamente
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'; Name = 'SearchboxTaskbarMode'; Value = 1; Type = 'DWord' }               # búsqueda: solo icono
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StuckRects3'; Name = 'Settings'; Index = 8; Value = 3; Type = 'BinaryByte' } # ocultar barra automáticamente
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; Name = 'AppsUseLightTheme'; Value = 0; Type = 'DWord' }       # apps en oscuro
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; Name = 'SystemUsesLightTheme'; Value = 0; Type = 'DWord' }    # Windows en oscuro
                @{ Path = 'HKCU:\Control Panel\Desktop'; Name = 'AutoColorization'; Value = 1; Type = 'DWord' }                                                # énfasis según el fondo
                # Añadidos: quitar las líneas que no se quieran
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'HideFileExt'; Value = 0; Type = 'DWord' }              # mostrar extensiones
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'Hidden'; Value = 1; Type = 'DWord' }                   # mostrar archivos ocultos
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'LaunchTo'; Value = 1; Type = 'DWord' }                 # el Explorador abre "Este equipo"
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'ShowTaskViewButton'; Value = 0; Type = 'DWord' }       # sin botón Vista de tareas
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'ShowCopilotButton'; Value = 0; Type = 'DWord' }        # sin botón Copilot
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'Start_IrisRecommendations'; Value = 0; Type = 'DWord' } # sin recomendaciones en Inicio
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'Start_AccountNotifications'; Value = 0; Type = 'DWord' } # sin avisos de cuenta en Inicio
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings'; Name = 'TaskbarEndTask'; Value = 1; Type = 'DWord' } # "Finalizar tarea" en la barra
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'; Name = 'BingSearchEnabled'; Value = 0; Type = 'DWord' }                  # sin Bing en la búsqueda
                @{ Path = 'HKCU:\Software\Policies\Microsoft\Windows\Explorer'; Name = 'DisableSearchBoxSuggestions'; Value = 1; Type = 'DWord' }            # sin resultados web
                @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings'; Name = 'IsDynamicSearchBoxEnabled'; Value = 0; Type = 'DWord' }  # sin "destacados de búsqueda"
            )
        }

        @{
            Id = 'Cleanup'; Default = $true
            Description = 'Borra carpetas sobrantes de apps eliminadas, telemetría, caché de Windows Update y temporales (no reversible)'
            Paths = @(
                # Edge / WebView2 / Edge Update (solo si ya no están instalados)
                @{ Path = '%ProgramFiles(x86)%\Microsoft\EdgeCore'; Why = 'Binarios sobrantes de Edge/WebView2'
                   UnlessExists = @('%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe', '%ProgramFiles(x86)%\Microsoft\EdgeWebView\Application\*\msedgewebview2.exe') }
                @{ Path = '%ProgramFiles(x86)%\Microsoft\Edge';        Why = 'Resto de Edge';     UnlessExists = @('%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe') }
                @{ Path = '%ProgramFiles(x86)%\Microsoft\EdgeWebView'; Why = 'Resto de WebView2'; UnlessExists = @('%ProgramFiles(x86)%\Microsoft\EdgeWebView\Application\*\msedgewebview2.exe') }
                @{ Path = '%ProgramFiles(x86)%\Microsoft\Temp';        Why = 'Carpeta temporal vacía de Edge Update'; OnlyIfEmpty = $true }
                @{ Path = '%ProgramData%\Microsoft\EdgeUpdate';        Why = 'Datos de Edge Update'; UnlessExists = @('%ProgramFiles(x86)%\Microsoft\EdgeUpdate') }
                @{ Path = '%LOCALAPPDATA%\Microsoft\Edge';             Why = 'Perfil de Edge';       UnlessExists = @('%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe') }
                @{ Path = '%LOCALAPPDATA%\Microsoft\EdgeUpdate';       Why = 'Datos de Edge Update'; UnlessExists = @('%ProgramFiles(x86)%\Microsoft\EdgeUpdate') }
                # HP / Intel (sus servicios están deshabilitados)
                @{ Path = '%ProgramData%\HP\HP Touchpoint Analytics Client'; Why = 'Datos de HP Insights Analytics' }
                @{ Path = '%ProgramData%\HP\HP TechPulse SmartHealth';       Why = 'Datos de HP TechPulse' }
                @{ Path = '%ProgramData%\HP\StreamLog';                      Why = 'Registros de HP' }
                @{ Path = '%ProgramData%\Intel\IGSDS';                       Why = 'Caché de Intel Shader Distributor' }
                # IA
                @{ Path = '%LOCALAPPDATA%\CoreAIPlatform.00'; Why = 'Almacén de Recall' }
                # Telemetría e informes de errores
                @{ Path = '%ProgramData%\Microsoft\Diagnosis';               Contents = $true; Why = 'Registros de telemetría' }
                @{ Path = '%ProgramData%\Microsoft\Windows\WER\ReportArchive'; Contents = $true; Why = 'Informes de errores' }
                @{ Path = '%ProgramData%\Microsoft\Windows\WER\ReportQueue';   Contents = $true; Why = 'Informes de errores' }
                # Cachés y temporales (Windows Update vuelve a descargar lo que necesite)
                @{ Path = '%windir%\SoftwareDistribution\Download'; Contents = $true; StopService = 'wuauserv'; Why = 'Caché de descargas de Windows Update' }
                @{ Path = '%TEMP%';            Contents = $true; OlderThanDays = 1; Why = 'Temporales del usuario' }
                @{ Path = '%windir%\Temp';     Contents = $true; OlderThanDays = 1; Why = 'Temporales de Windows' }
                @{ Path = '%windir%\SystemTemp'; Contents = $true; OlderThanDays = 1; Why = 'Temporales del sistema' }
            )
        }

        @{
            Id = 'VBScript'; Default = $false
            Description = 'Quita VBScript (obsoleto; algún instalador antiguo podría necesitarlo)'
            Capabilities = @('VBSCRIPT~~~~')
        }

        @{
            Id = 'SvcHostGrouping'; Default = $true
            Description = 'Agrupa servicios en menos procesos svchost (lo que más reduce el número de procesos)'
            Registry = @(
                # Umbral mayor que la RAM instalada: Windows deja de separar un svchost por servicio
                @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control'; Name = 'SvcHostSplitThresholdInKB'; Value = 67108864; Type = 'DWord' }
            )
        }

        @{
            # Los servicios de Defender están protegidos: desactivarlos a mano en modo seguro (Start = 4 en regedit).
            # Este bloque aplica directivas/tareas y guarda su estado previo para poder revertir con -Restore.
            Id = 'Defender'; Default = $false
            Description = 'Directivas y tareas de Defender (sus servicios se desactivan a mano en modo seguro)'
            Special = 'Defender'
            Services = @(
                @{ Name = 'WinDefend';           Start = 'Disabled'; Why = 'Antivirus Defender' }
                @{ Name = 'WdNisSvc';            Start = 'Disabled'; Why = 'Inspección de red de Defender' }
                @{ Name = 'WdNisDrv';            Start = 'Disabled'; Why = 'Driver de inspección de red' }
                @{ Name = 'WdFilter';            Start = 'Disabled'; Why = 'Minifiltro de Defender' }
                @{ Name = 'WdBoot';              Start = 'Disabled'; Why = 'Driver ELAM de Defender' }
                @{ Name = 'MDCoreSvc';           Start = 'Disabled'; Why = 'Servicio principal de Defender' }
                @{ Name = 'Sense';               Start = 'Disabled'; Why = 'Defender for Endpoint' }
                @{ Name = 'webthreatdefsvc';     Start = 'Disabled'; Why = 'Defensa contra amenazas web' }
                @{ Name = 'webthreatdefusersvc'; Start = 'Disabled'; UserService = $true; Why = 'Defensa contra amenazas web' }
            )
            Tasks = @(
                @{ Path = '\Microsoft\Windows\Windows Defender\'; Name = '*' }
            )
            Registry = @(
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender'; Name = 'DisableAntiSpyware'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender'; Name = 'DisableRoutinelyTakingAction'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Real-Time Protection'; Name = 'DisableRealtimeMonitoring'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Real-Time Protection'; Name = 'DisableBehaviorMonitoring'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Real-Time Protection'; Name = 'DisableOnAccessProtection'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Real-Time Protection'; Name = 'DisableScanOnRealtimeEnable'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Real-Time Protection'; Name = 'DisableIOAVProtection'; Value = 1; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Spynet'; Name = 'SpynetReporting'; Value = 0; Type = 'DWord' }
                @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Spynet'; Name = 'SubmitSamplesConsent'; Value = 2; Type = 'DWord' }
            )
            Capabilities = @('Microsoft.Windows.Sense.Client~~~~')
        }
    )
}
#endregion

#region ======================== MOTOR ========================
# Los módulos Appx/DISM y Set-Service se comportan distinto en PowerShell 7
if ($PSVersionTable.PSEdition -eq 'Core') { throw 'Ejecuta el script con Windows PowerShell 5.1 (powershell.exe), no con PowerShell 7 (pwsh).' }
$ErrorActionPreference = 'Stop'
$ScriptPath = $MyInvocation.MyCommand.Path
$DataDir   = Join-Path $env:USERPROFILE 'Clean11'      # logs y copias, fijos aunque el script se mueva
$LogDir    = Join-Path $DataDir 'logs'
$BackupDir = Join-Path $DataDir 'backups'
$Stamp     = Get-Date -Format 'yyyyMMdd-HHmmss'
$SvcRoot   = 'HKLM:\SYSTEM\CurrentControlSet\Services'
$X86       = ${env:ProgramFiles(x86)}
$StartMap  = @{ 'Boot' = 0; 'System' = 1; 'Automatic' = 2; 'Manual' = 3; 'Disabled' = 4 }
$StartName = @{ 0 = 'Boot'; 1 = 'System'; 2 = 'Automatic'; 3 = 'Manual'; 4 = 'Disabled' }
$IsAdmin   = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$DryRun    = -not $Apply
$Results   = New-Object System.Collections.Generic.List[object]
$State     = [ordered]@{ Meta = @{}; Services = @(); Registry = @(); Tasks = @(); RunEntries = @(); Capabilities = @(); Features = @(); Appx = @(); Win32 = @(); Paths = @(); DriverPackages = @() }
$StateFile = $null

#region utilidades
function Write-Info($msg, $color = 'Gray') { Write-Host $msg -ForegroundColor $color }

function Add-Result($Block, $Kind, $Item, $Current, $Action, $Detail = '') {
    $Results.Add([pscustomobject]@{ Bloque = $Block; Tipo = $Kind; Elemento = $Item; Actual = $Current; Accion = $Action; Detalle = $Detail })
}

# El estado se guarda tras cada cambio para poder revertir aunque la ejecución se interrumpa
function Save-State {
    if ($StateFile) { $State | ConvertTo-Json -Depth 6 | Out-File -LiteralPath $StateFile -Encoding utf8 }
}

function Get-Measurement {
    $os  = Get-CimInstance Win32_OperatingSystem
    $mem = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory
    [pscustomobject]@{
        Fecha      = (Get-Date).ToString('s')
        Procesos   = (Get-Process).Count
        Svchost    = @(Get-Process svchost -ErrorAction SilentlyContinue).Count
        Servicios  = @(Get-CimInstance Win32_Service -Filter "State='Running'").Count
        RAMenUsoGB = [math]::Round(($os.TotalVisibleMemorySize / 1KB - $mem.AvailableMBytes) / 1KB, 2)
        CommitGB   = [math]::Round($mem.CommittedBytes / 1GB, 2)
    }
}

# Las instancias por usuario (p. ej. CDPUserSvc_be45d) heredan la protección de su plantilla
function Test-Protected($name, $protected) {
    $base = $name -replace '_[0-9a-f]{4,}$', ''
    return ($protected -contains $name) -or ($protected -contains $base)
}

# Condiciones UnlessHardware / UnlessLanguage: devuelve el motivo para no tocar el elemento, o $null
$script:HwCache = @{}
function Test-Hardware($kind) {
    if (-not $script:HwCache.ContainsKey($kind)) {
        $script:HwCache[$kind] = switch ($kind) {
            'Touch' {
                # GetSystemMetrics(SM_DIGITIZER = 94): bits 0-3 = pantalla táctil o lápiz, integrados o externos
                if (-not ('Clean11.Native' -as [type])) {
                    Add-Type -Namespace Clean11 -Name Native -MemberDefinition '[DllImport("user32.dll")] public static extern int GetSystemMetrics(int nIndex);'
                }
                ([Clean11.Native]::GetSystemMetrics(94) -band 0x0F) -ne 0
            }
            'WWAN'  { @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object NdisPhysicalMedium -eq 8).Count -gt 0 }  # 8 = Wireless WAN
            default { $false }
        }
    }
    return $script:HwCache[$kind]
}

function Test-UserLanguage($tag) {
    $tags = @([Globalization.CultureInfo]::InstalledUICulture.Name, (Get-UICulture).Name)
    try { $tags += @(Get-WinUserLanguageList | ForEach-Object LanguageTag) } catch { }
    return $tags -contains $tag
}

function Get-SkipReason($item) {
    if ($item -isnot [hashtable]) { return $null }
    if ($item.UnlessHardware -and (Test-Hardware $item.UnlessHardware)) { return "Este equipo tiene hardware '$($item.UnlessHardware)'" }
    if ($item.UnlessLanguage -and (Test-UserLanguage $item.UnlessLanguage)) { return "$($item.UnlessLanguage) es idioma de Windows o del usuario" }
    return $null
}

# Ejecuta un bloque de PowerShell como SYSTEM mediante una tarea temporal (para lo que el administrador no puede tocar)
function Invoke-AsSystem([string]$Command, [int]$TimeoutSec = 120) {
    $name = "Clean11-System-$Stamp"
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($Command))
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -EncodedCommand $enc"
    Register-ScheduledTask -TaskName $name -Action $action -User 'SYSTEM' -RunLevel Highest -Force | Out-Null
    try {
        $t0 = Get-Date
        Start-ScheduledTask -TaskName $name
        do {
            Start-Sleep -Milliseconds 500
            $info = Get-ScheduledTaskInfo -TaskName $name
            $done = $info.LastRunTime -ge $t0.AddSeconds(-1) -and (Get-ScheduledTask -TaskName $name).State -ne 'Running'
        } until ($done -or ((Get-Date) - $t0).TotalSeconds -gt $TimeoutSec)
    } finally { Unregister-ScheduledTask -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue }
}
#endregion

#region servicios
function Get-ServiceTargets($item) {
    $names = @()
    if (Test-Path -LiteralPath "$SvcRoot\$($item.Name)") { $names += $item.Name }
    if ($item.UserService) {
        $names += Get-ChildItem -LiteralPath $SvcRoot -ErrorAction SilentlyContinue |
            Where-Object { $_.PSChildName -like "$($item.Name)_*" } | ForEach-Object { $_.PSChildName }
    }
    return $names
}

function Get-ServiceStart($name) {
    $p = Get-ItemProperty -LiteralPath "$SvcRoot\$name" -ErrorAction SilentlyContinue
    if ($null -eq $p -or $null -eq $p.Start) { return $null }
    [pscustomobject]@{ Start = [int]$p.Start; Delayed = [int]($p.DelayedAutostart -as [int]) }
}

function Set-ServiceStart($name, [int]$start, $isTemplateOrInstance) {
    # Primero vía SCM; si falla (drivers, servicios por usuario, servicios protegidos) se escribe Start en el registro
    if (-not $isTemplateOrInstance -and $start -ge 2 -and (Get-Service -Name $name -ErrorAction SilentlyContinue)) {
        try { Set-Service -Name $name -StartupType $StartName[$start] -ErrorAction Stop; return 'SCM' } catch { }
    }
    Set-ItemProperty -LiteralPath "$SvcRoot\$name" -Name Start -Value $start -Type DWord -ErrorAction Stop
    if ($start -ne 2) { Set-ItemProperty -LiteralPath "$SvcRoot\$name" -Name DelayedAutostart -Value 0 -Type DWord -ErrorAction SilentlyContinue }
    return 'Registro'
}

function Invoke-ServiceItems($block, $protected, [ref]$defenderFailures) {
    foreach ($item in @($block.Services)) {
        if (-not $item) { continue }
        $skip = Get-SkipReason $item
        if ($skip) { Add-Result $block.Id 'Servicio' $item.Name '-' 'Omitido' $skip; continue }
        $targets = @(Get-ServiceTargets $item)
        if ($targets.Count -eq 0) { Add-Result $block.Id 'Servicio' $item.Name '-' 'Omitido' 'No existe en este equipo'; continue }
        $want = $StartMap[$item.Start]
        foreach ($name in $targets) {
            if ($block.Id -ne 'Keep' -and $want -eq 4 -and (Test-Protected $name $protected)) {
                Add-Result $block.Id 'Servicio' $name '-' 'Protegido' 'En la lista Protected'; continue
            }
            $cur = Get-ServiceStart $name
            if ($null -eq $cur) { Add-Result $block.Id 'Servicio' $name '-' 'Omitido' 'Sin valor Start'; continue }
            $curTxt = $StartName[$cur.Start]
            if ($cur.Start -eq $want) { Add-Result $block.Id 'Servicio' $name $curTxt 'Ya correcto' $item.Why; continue }
            if ($DryRun) {
                $note = $item.Why
                if ($block.Special -eq 'Defender') { $note += ' (en modo seguro, a mano)' }
                Add-Result $block.Id 'Servicio' $name $curTxt "-> $($item.Start)" $note; continue
            }
            $State.Services += [pscustomobject]@{ Name = $name; Start = $cur.Start; Delayed = $cur.Delayed }
            Save-State
            try {
                $how = Set-ServiceStart $name $want ($name -ne $item.Name -or $item.UserService)
                Add-Result $block.Id 'Servicio' $name $curTxt "-> $($item.Start)" "OK ($how)"
            } catch {
                if ($block.Special -eq 'Defender') { $defenderFailures.Value += $name }
                Add-Result $block.Id 'Servicio' $name $curTxt 'ERROR' $_.Exception.Message
            }
        }
    }
}
#endregion

#region tareas, registro, inicio
$script:AllTasks = $null
function Invoke-TaskItems($block) {
    if (-not $block.Tasks) { return }
    if ($null -eq $script:AllTasks) { $script:AllTasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue) }
    $denied = @()
    foreach ($item in @($block.Tasks)) {
        $skip = Get-SkipReason $item
        if ($skip) { Add-Result $block.Id 'Tarea' "$($item.Path)$($item.Name)" '-' 'Omitido' $skip; continue }
        $hits = @($script:AllTasks | Where-Object { $_.TaskPath -like $item.Path -and $_.TaskName -like $item.Name })
        if ($hits.Count -eq 0) { Add-Result $block.Id 'Tarea' "$($item.Path)$($item.Name)" '-' 'Omitido' 'No existe'; continue }
        foreach ($t in $hits) {
            $id = "$($t.TaskPath)$($t.TaskName)"
            if ($t.State -eq 'Disabled') { Add-Result $block.Id 'Tarea' $id 'Disabled' 'Ya correcto'; continue }
            if ($DryRun) { Add-Result $block.Id 'Tarea' $id "$($t.State)" '-> Disabled'; continue }
            $State.Tasks += [pscustomobject]@{ TaskPath = $t.TaskPath; TaskName = $t.TaskName; State = "$($t.State)" }
            try { Disable-ScheduledTask -TaskPath $t.TaskPath -TaskName $t.TaskName -ErrorAction Stop | Out-Null; Add-Result $block.Id 'Tarea' $id "$($t.State)" '-> Disabled' 'OK' }
            catch { $denied += $t }
        }
    }
    # Tareas propiedad de SYSTEM (p. ej. WindowsAI): el administrador recibe "Acceso denegado"; se reintenta como SYSTEM
    if ($denied.Count) {
        $cmd = ($denied | ForEach-Object { "Disable-ScheduledTask -TaskPath '$($_.TaskPath)' -TaskName '$($_.TaskName)' -ErrorAction SilentlyContinue" }) -join "`n"
        try { Invoke-AsSystem $cmd } catch { }
        foreach ($t in $denied) {
            $id = "$($t.TaskPath)$($t.TaskName)"
            $now = Get-ScheduledTask -TaskPath $t.TaskPath -TaskName $t.TaskName -ErrorAction SilentlyContinue
            if ("$($now.State)" -eq 'Disabled') { Add-Result $block.Id 'Tarea' $id "$($t.State)" '-> Disabled' 'OK (como SYSTEM)' }
            else { Add-Result $block.Id 'Tarea' $id "$($t.State)" 'ERROR' 'Acceso denegado también como SYSTEM' }
        }
    }
    Save-State
}

function Invoke-RegistryItems($block) {
    foreach ($item in @($block.Registry)) {
        if (-not $item) { continue }
        $id = "$($item.Path)\$($item.Name)"
        $existed = $false; $old = $null; $oldType = $null
        if (Test-Path -LiteralPath $item.Path) {
            $key = Get-Item -LiteralPath $item.Path
            if ($key.GetValueNames() -contains $item.Name) {
                $existed = $true; $old = $key.GetValue($item.Name); $oldType = "$($key.GetValueKind($item.Name))"
            }
        }
        if ($item.Type -eq 'BinaryByte') {
            $id = "$id[$($item.Index)]"
            if (-not $existed -or $oldType -ne 'Binary' -or @($old).Count -le $item.Index) { Add-Result $block.Id 'Registro' $id '-' 'Omitido' 'Valor binario no encontrado'; continue }
            $curByte = [int]$old[$item.Index]
            if ($curByte -eq $item.Value) { Add-Result $block.Id 'Registro' $id "$curByte" 'Ya correcto'; continue }
            if ($DryRun) { Add-Result $block.Id 'Registro' $id "$curByte" "-> $($item.Value)"; continue }
            $State.Registry += [pscustomobject]@{ Path = $item.Path; Name = $item.Name; Existed = $true; Value = [int[]]$old; Type = 'Binary' }
            try {
                $new = [byte[]]$old.Clone(); $new[$item.Index] = [byte]$item.Value
                New-ItemProperty -LiteralPath $item.Path -Name $item.Name -Value $new -PropertyType Binary -Force | Out-Null
                # El Explorador sobrescribe StuckRects3 al cerrarse: hay que reiniciarlo sin que guarde (ver final)
                if ($item.Path -like '*StuckRects*') { $script:RestartExplorer = $true }
                Add-Result $block.Id 'Registro' $id "$curByte" "-> $($item.Value)" 'OK'
            } catch { Add-Result $block.Id 'Registro' $id "$curByte" 'ERROR' $_.Exception.Message }
            continue
        }
        $curTxt = '<no definido>'; if ($existed) { $curTxt = "$old" }
        if ($existed -and "$old" -eq "$($item.Value)") { Add-Result $block.Id 'Registro' $id $curTxt 'Ya correcto'; continue }
        if ($DryRun) { Add-Result $block.Id 'Registro' $id $curTxt "-> $($item.Value)"; continue }
        $saved = $old; if ($oldType -eq 'Binary') { $saved = [int[]]$old }
        $State.Registry += [pscustomobject]@{ Path = $item.Path; Name = $item.Name; Existed = $existed; Value = $saved; Type = $oldType }
        try {
            if (-not (Test-Path -LiteralPath $item.Path)) { New-Item -Path $item.Path -Force | Out-Null }
            New-ItemProperty -LiteralPath $item.Path -Name $item.Name -Value $item.Value -PropertyType $item.Type -Force | Out-Null
            Add-Result $block.Id 'Registro' $id $curTxt "-> $($item.Value)" 'OK'
        } catch { Add-Result $block.Id 'Registro' $id $curTxt 'ERROR' $_.Exception.Message }
    }
    Save-State
}

function Invoke-RunEntryItems($block) {
    foreach ($item in @($block.RunEntries)) {
        if (-not $item -or -not (Test-Path -LiteralPath $item.Path)) { continue }
        $key = Get-Item -LiteralPath $item.Path
        $hits = @($key.GetValueNames() | Where-Object { $_ -like $item.Name })
        if ($hits.Count -eq 0) { Add-Result $block.Id 'Inicio' $item.Name '-' 'Omitido' 'No existe'; continue }
        foreach ($n in $hits) {
            if ($DryRun) { Add-Result $block.Id 'Inicio' $n 'Presente' '-> Quitar'; continue }
            $State.RunEntries += [pscustomobject]@{ Path = $item.Path; Name = $n; Value = $key.GetValue($n) }
            try { Remove-ItemProperty -LiteralPath $item.Path -Name $n -ErrorAction Stop; Add-Result $block.Id 'Inicio' $n 'Presente' '-> Quitar' 'OK' }
            catch { Add-Result $block.Id 'Inicio' $n 'Presente' 'ERROR' $_.Exception.Message }
        }
    }
    Save-State
}
#endregion

#region capacidades, características, appx, win32
$script:Caps = $null
function Invoke-CapabilityItems($block) {
    if (-not $block.Capabilities) { return }
    if (-not $IsAdmin) {
        foreach ($c in $block.Capabilities) { $n = $c; if ($c -is [hashtable]) { $n = $c.Name }; Add-Result $block.Id 'Capacidad' $n '?' 'Sin verificar' 'Requiere administrador' }
        return
    }
    if ($null -eq $script:Caps) { $script:Caps = @(Get-WindowsCapability -Online | Where-Object State -eq 'Installed') }
    foreach ($entry in @($block.Capabilities)) {
        $pattern = $entry; if ($entry -is [hashtable]) { $pattern = $entry.Name }
        $skip = Get-SkipReason $entry
        if ($skip) { Add-Result $block.Id 'Capacidad' $pattern '-' 'Omitido' $skip; continue }
        $hits = @($script:Caps | Where-Object { $_.Name -like "$pattern*" })
        if ($hits.Count -eq 0) { Add-Result $block.Id 'Capacidad' $pattern '-' 'Omitido' 'No instalada'; continue }
        foreach ($c in $hits) {
            if ($DryRun) { Add-Result $block.Id 'Capacidad' $c.Name 'Instalada' '-> Quitar'; continue }
            try { Remove-WindowsCapability -Online -Name $c.Name -ErrorAction Stop | Out-Null; $State.Capabilities += $c.Name; Add-Result $block.Id 'Capacidad' $c.Name 'Instalada' '-> Quitar' 'OK' }
            catch { Add-Result $block.Id 'Capacidad' $c.Name 'Instalada' 'ERROR' $_.Exception.Message }
            Save-State
        }
    }
}

function Invoke-FeatureItems($block) {
    foreach ($f in @($block.Features)) {
        if (-not $f) { continue }
        if (-not $IsAdmin) { Add-Result $block.Id 'Característica' $f '?' 'Sin verificar' 'Requiere administrador'; continue }
        $feat = Get-WindowsOptionalFeature -Online -FeatureName $f -ErrorAction SilentlyContinue
        if (-not $feat) { Add-Result $block.Id 'Característica' $f '-' 'Omitido' 'No existe'; continue }
        if ("$($feat.State)" -ne 'Enabled') { Add-Result $block.Id 'Característica' $f "$($feat.State)" 'Ya correcto'; continue }
        if ($DryRun) { Add-Result $block.Id 'Característica' $f 'Enabled' '-> Disabled'; continue }
        try { Disable-WindowsOptionalFeature -Online -FeatureName $f -NoRestart -WarningAction SilentlyContinue -ErrorAction Stop | Out-Null; $State.Features += $f; Add-Result $block.Id 'Característica' $f 'Enabled' '-> Disabled' 'OK' }
        catch { Add-Result $block.Id 'Característica' $f 'Enabled' 'ERROR' $_.Exception.Message }
        Save-State
    }
}

$script:AppxAll = $null; $script:AppxProv = $null

# Eliminado = ninguna cuenta lo tiene ya como "Installed" (las bajas pendientes se completan solas)
function Test-AppxGone($fullName) {
    $q = @(Get-AppxPackage -AllUsers | Where-Object PackageFullName -eq $fullName)
    if ($q.Count -eq 0) { return $true }
    return -not @($q.PackageUserInformation | Where-Object { "$($_.InstallState)" -eq 'Installed' }).Count
}

function Invoke-AppxItems($block) {
    if (-not $block.Appx) { return }
    if ($null -eq $script:AppxAll) {
        if ($IsAdmin) { $script:AppxAll = @(Get-AppxPackage -AllUsers); $script:AppxProv = @(Get-AppxProvisionedPackage -Online) }
        else { $script:AppxAll = @(Get-AppxPackage); $script:AppxProv = @() }
    }
    $store = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Appx\AppxAllUserStore'
    foreach ($item in @($block.Appx)) {
        $pkgs = @($script:AppxAll | Where-Object { $_.Name -like $item.Name } | Sort-Object PackageFullName -Unique)
        $prov = @($script:AppxProv | Where-Object { $_.DisplayName -like $item.Name })
        if ($pkgs.Count -eq 0 -and $prov.Count -eq 0) { Add-Result $block.Id 'App' $item.Name '-' 'Omitido' 'No instalada'; continue }
        foreach ($p in $pkgs) {
            $how = 'normal'; if ($item.System) { $how = 'sistema (EndOfLife)' }
            if ($IsAdmin -and (Test-AppxGone $p.PackageFullName)) { Add-Result $block.Id 'App' $p.Name 'Baja pendiente' 'Ya correcto' 'Windows la termina de quitar solo'; continue }
            if ($DryRun) { Add-Result $block.Id 'App' $p.Name 'Instalada' '-> Quitar' $how; continue }
            # Cuentas que tienen el paquete: los modelos de IA, por ejemplo, están instalados para LocalService (S-1-5-19)
            $sids = @()
            try { $sids = @($p.PackageUserInformation | ForEach-Object { $_.UserSecurityId.Sid } | Where-Object { $_ } | Select-Object -Unique) } catch { }
            try {
                # Paquetes de sistema: marcarlos como fin de vida permite a Remove-AppxPackage quitarlos (método de WinUtil)
                if ($item.System) {
                    $eol = @('S-1-5-18', ([Security.Principal.WindowsIdentity]::GetCurrent()).User.Value) + $sids | Select-Object -Unique
                    foreach ($sid in $eol) { New-Item -Path "$store\EndOfLife\$sid\$($p.PackageFullName)" -Force | Out-Null }
                }
                # Deprovisioned evita que vuelva a instalarse en actualizaciones de características
                New-Item -Path "$store\Deprovisioned\$($p.PackageFamilyName)" -Force | Out-Null
                try { Remove-AppxPackage -Package $p.PackageFullName -AllUsers -ErrorAction Stop }
                catch { foreach ($sid in $sids) { Remove-AppxPackage -Package $p.PackageFullName -User $sid -ErrorAction SilentlyContinue } }
                if (-not (Test-AppxGone $p.PackageFullName)) { throw "Sigue instalada para: $($sids -join ', ')" }
                $State.Appx += [pscustomobject]@{ Name = $p.Name; FullName = $p.PackageFullName; Kind = 'Installed' }
                Add-Result $block.Id 'App' $p.Name 'Instalada' '-> Quitar' "OK ($how)"
            } catch { Add-Result $block.Id 'App' $p.Name 'Instalada' 'ERROR' $_.Exception.Message }
            Save-State
        }
        foreach ($p in $prov) {
            if ($DryRun) { Add-Result $block.Id 'App' $p.DisplayName 'Aprovisionada' '-> Quitar'; continue }
            try {
                try { Remove-AppxProvisionedPackage -Online -PackageName $p.PackageName -AllUsers -ErrorAction Stop | Out-Null }
                catch {
                    # Al quitar un paquete se van también sus dependientes: si ya no está aprovisionado no es un error
                    if (Get-AppxProvisionedPackage -Online | Where-Object PackageName -eq $p.PackageName) {
                        Remove-AppxProvisionedPackage -Online -PackageName $p.PackageName -ErrorAction Stop | Out-Null
                    }
                }
                $State.Appx += [pscustomobject]@{ Name = $p.DisplayName; FullName = $p.PackageName; Kind = 'Provisioned' }
                Add-Result $block.Id 'App' $p.DisplayName 'Aprovisionada' '-> Quitar' 'OK'
            } catch { Add-Result $block.Id 'App' $p.DisplayName 'Aprovisionada' 'ERROR' $_.Exception.Message }
            Save-State
        }
    }
}

function Invoke-Win32Items($block) {
    if (-not $block.Win32) { return }
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { Add-Result $block.Id 'Programa' '(winget)' '-' 'Omitido' 'winget no disponible'; return }
    foreach ($item in @($block.Win32)) {
        $null = winget list --name $item.Name --exact --accept-source-agreements --disable-interactivity 2>$null
        if ($LASTEXITCODE -ne 0) { Add-Result $block.Id 'Programa' $item.Name '-' 'Omitido' 'No instalado'; continue }
        if ($DryRun) { Add-Result $block.Id 'Programa' $item.Name 'Instalado' '-> Desinstalar' 'winget'; continue }
        $null = winget uninstall --name $item.Name --exact --silent --force --accept-source-agreements --disable-interactivity 2>$null
        if ($LASTEXITCODE -eq 0) { $State.Win32 += $item.Name; Add-Result $block.Id 'Programa' $item.Name 'Instalado' '-> Desinstalar' 'OK' }
        else { Add-Result $block.Id 'Programa' $item.Name 'Instalado' 'ERROR' "winget código $LASTEXITCODE" }
        Save-State
    }
}
#endregion

#region carpetas
function Get-FolderMB($files) { [math]::Round((($files | Measure-Object Length -Sum).Sum) / 1MB, 1) }

function Invoke-PathItems($block) {
    foreach ($item in @($block.Paths)) {
        if (-not $item) { continue }
        $path = [Environment]::ExpandEnvironmentVariables($item.Path)
        if (-not (Test-Path -LiteralPath $path)) { Add-Result $block.Id 'Carpeta' $path '-' 'Omitido' 'No existe'; continue }
        # Salvaguarda: no borrar restos de algo que sigue instalado
        $inUse = @($item.UnlessExists | Where-Object { $_ } | ForEach-Object { [Environment]::ExpandEnvironmentVariables($_) } | Where-Object { Test-Path $_ })
        if ($inUse.Count) { Add-Result $block.Id 'Carpeta' $path '-' 'Omitido' "Sigue instalado: $($inUse[0])"; continue }
        $files = @(Get-ChildItem -LiteralPath $path -Recurse -File -Force -ErrorAction SilentlyContinue)
        if ($item.OnlyIfEmpty -and $files.Count) { Add-Result $block.Id 'Carpeta' $path "$($files.Count) archivos" 'Omitido' 'No está vacía'; continue }
        if ($item.OlderThanDays) { $limit = (Get-Date).AddDays(-$item.OlderThanDays); $files = @($files | Where-Object LastWriteTime -lt $limit) }
        if ($item.Contents -and $files.Count -eq 0) { Add-Result $block.Id 'Carpeta' $path 'Vacía' 'Ya correcto' $item.Why; continue }
        $mb = Get-FolderMB $files
        $verb = 'Borrar'; if ($item.Contents) { $verb = 'Vaciar' }
        if ($DryRun) { Add-Result $block.Id 'Carpeta' $path "$mb MB" "-> $verb" $item.Why; continue }
        if ($item.StopService) { Stop-Service -Name $item.StopService -Force -ErrorAction SilentlyContinue }
        # Los archivos en uso se saltan sin error; el resto se borra
        if (-not $item.Contents)   { Remove-Item -LiteralPath $path -Recurse -Force -Confirm:$false -ErrorAction SilentlyContinue }
        elseif ($item.OlderThanDays) { $files | Remove-Item -Force -Confirm:$false -ErrorAction SilentlyContinue }
        else { Get-ChildItem -LiteralPath $path -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -Confirm:$false -ErrorAction SilentlyContinue }
        $left = 0; if (Test-Path -LiteralPath $path) { $left = Get-FolderMB @($files | Where-Object { Test-Path -LiteralPath $_.FullName }) }
        $State.Paths += [pscustomobject]@{ Path = $path; MB = $mb }
        if ($left -gt 0) { Add-Result $block.Id 'Carpeta' $path "$mb MB" "-> $verb" "Parcial: $left MB en uso" }
        else { Add-Result $block.Id 'Carpeta' $path "$mb MB" "-> $verb" 'OK' }
        Save-State
    }
}
#endregion

#region paquetes de drivers
function Invoke-DriverPackageItems($block) {
    if (-not $block.DriverPackages) { return }
    if (-not $IsAdmin) { foreach ($d in $block.DriverPackages) { Add-Result $block.Id 'Driver' $d '?' 'Sin verificar' 'Requiere administrador' }; return }
    # Get-WindowsDriver da el nombre publicado (oemNN.inf) y el original sin depender del idioma de pnputil
    $drivers = @(Get-WindowsDriver -Online -ErrorAction SilentlyContinue)
    foreach ($inf in @($block.DriverPackages)) {
        $hits = @($drivers | Where-Object { (Split-Path $_.OriginalFileName -Leaf) -eq $inf })
        if ($hits.Count -eq 0) { Add-Result $block.Id 'Driver' $inf '-' 'Omitido' 'No instalado'; continue }
        foreach ($d in $hits) {
            $id = "$inf ($($d.Driver), $($d.Version))"
            if ($DryRun) { Add-Result $block.Id 'Driver' $id 'Instalado' '-> Quitar' $d.ProviderName; continue }
            $null = & pnputil.exe /delete-driver $d.Driver /uninstall /force
            if ($LASTEXITCODE -eq 0) { $State.DriverPackages += $id; Add-Result $block.Id 'Driver' $id 'Instalado' '-> Quitar' 'OK' }
            else { Add-Result $block.Id 'Driver' $id 'Instalado' 'ERROR' "pnputil código $LASTEXITCODE" }
            Save-State
        }
    }
}
#endregion

#region Defender
# Con la protección contra alteraciones activa, Windows revierte cualquier cambio: el bloque se omite al aplicar
function Test-DefenderReady($block) {
    try { $s = Get-MpComputerStatus -ErrorAction Stop } catch { return $true }   # Defender ya no responde: nada que bloquear
    if ($s.IsTamperProtected) {
        Add-Result $block.Id 'Requisito' 'Protección contra alteraciones' 'Activada' 'BLOQUEA' 'Desactívala a mano: Seguridad de Windows > Protección antivirus > Administrar configuración'
        return $DryRun
    }
    if (-not $DryRun) {
        try {
            Set-MpPreference -DisableRealtimeMonitoring $true -DisableBehaviorMonitoring $true -DisableIOAVProtection $true `
                -DisableScriptScanning $true -MAPSReporting 0 -SubmitSamplesConsent 2 -ErrorAction Stop
            Add-Result $block.Id 'Preferencia' 'Set-MpPreference' 'Activado' '-> Desactivado' 'OK'
        } catch { Add-Result $block.Id 'Preferencia' 'Set-MpPreference' '?' 'ERROR' $_.Exception.Message }
    }
    return $true
}
#endregion

#region Edge, WebView2 y Edge Update
$EdgeProducts = @(
    @{ Id = 'Edge'; Name = 'Microsoft Edge'; Setup = "$X86\Microsoft\Edge\Application\*\Installer\setup.exe"; Kill = @('msedge', 'identity_helper')
       Args = '--uninstall --system-level --force-uninstall --delete-profile'; Exe = "$X86\Microsoft\Edge\Application\msedge.exe"; Dummy = $true }
    @{ Id = 'WebView2'; Name = 'WebView2 Runtime'; Setup = "$X86\Microsoft\EdgeWebView\Application\*\Installer\setup.exe"; Kill = @('msedgewebview2')
       Args = '--uninstall --msedgewebview --system-level --force-uninstall'; Exe = "$X86\Microsoft\EdgeWebView\Application\*\msedgewebview2.exe"; Dummy = $false }
)

function Invoke-EdgeRemoval($block) {
    if ($block.Products -contains 'Edge') {
        # Navegadores registrados en Windows (Helium, Chrome, Firefox, Brave…) además de Edge
        $others = @(Get-ChildItem 'HKLM:\SOFTWARE\Clients\StartMenuInternet', 'HKCU:\SOFTWARE\Clients\StartMenuInternet', 'HKLM:\SOFTWARE\WOW6432Node\Clients\StartMenuInternet' -ErrorAction SilentlyContinue |
            Where-Object { $_.PSChildName -notmatch 'Edge|IEXPLORE' } | ForEach-Object { $_.PSChildName })
        if (-not $others) { Add-Result $block.Id 'Aviso' 'Navegador' 'Ninguno más' 'AVISO' 'No hay otro navegador registrado: instala uno con winget antes o después' }
        $progId = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\https\UserChoice' -ErrorAction SilentlyContinue).ProgId
        if ($progId -like 'MSEdge*') { Add-Result $block.Id 'Aviso' 'Navegador predeterminado' $progId 'AVISO' 'Sigue siendo Edge: elige otro en Configuración > Aplicaciones > Aplicaciones predeterminadas' }
    }
    # Con este archivo ficticio el desinstalador oficial de Edge acepta quitarlo a nivel de sistema (método de WinUtil)
    $dummy = "$env:SystemRoot\SystemApps\Microsoft.MicrosoftEdge_8wekyb3d8bbwe\MicrosoftEdge.exe"
    foreach ($p in @($EdgeProducts | Where-Object { $block.Products -contains $_.Id })) {
        # Ordena por versión; carpetas sin nombre de versión quedan al principio en vez de provocar un error
        $setup = @(Get-ChildItem -Path $p.Setup -ErrorAction SilentlyContinue |
            Sort-Object { $v = $null; if ([version]::TryParse($_.Directory.Parent.Name, [ref]$v)) { $v } else { [version]'0.0' } })
        if ($setup.Count -eq 0) { Add-Result $block.Id 'Programa' $p.Name '-' 'Omitido' 'No instalado'; continue }
        $setup = $setup[-1].FullName
        if ($DryRun) { Add-Result $block.Id 'Programa' $p.Name 'Instalado' '-> Desinstalar' $setup; continue }
        Get-Process -Name $p.Kill -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        $created = $false; $dirCreated = $false
        try {
            if ($p.Dummy -and -not (Test-Path $dummy)) {
                $dirCreated = -not (Test-Path (Split-Path $dummy))
                New-Item -ItemType File -Path $dummy -Force | Out-Null; $created = $true
            }
            $proc = Start-Process -FilePath $setup -ArgumentList $p.Args -Wait -PassThru -WindowStyle Hidden
            Start-Sleep -Seconds 2
            if (Test-Path $p.Exe) { Add-Result $block.Id 'Programa' $p.Name 'Instalado' 'ERROR' "Sigue presente (código $($proc.ExitCode))" }
            else { $State.Win32 += $p.Name; Add-Result $block.Id 'Programa' $p.Name 'Instalado' '-> Desinstalar' "OK (código $($proc.ExitCode))" }
        } catch { Add-Result $block.Id 'Programa' $p.Name 'Instalado' 'ERROR' $_.Exception.Message }
        finally {
            if ($created) { Remove-Item -LiteralPath $dummy -Force -ErrorAction SilentlyContinue }
            if ($dirCreated) { Remove-Item -LiteralPath (Split-Path $dummy) -Force -Recurse -ErrorAction SilentlyContinue }
        }
        Save-State
    }
}

# Se ejecuta después de deshabilitar sus servicios y tareas (así quedan en state.json aunque luego se borren)
function Remove-EdgeUpdate($block) {
    $dir = "$X86\Microsoft\EdgeUpdate"; $exe = "$dir\MicrosoftEdgeUpdate.exe"
    if (-not (Test-Path $dir)) { Add-Result $block.Id 'Programa' 'Edge Update' '-' 'Omitido' 'No instalado'; return }
    $webview = Test-Path $EdgeProducts[1].Exe
    if ($DryRun) {
        $how = 'desinstalador oficial'; if ($webview) { $how = 'forzado: WebView2 sigue instalado y dejará de actualizarse solo' }
        Add-Result $block.Id 'Programa' 'Edge Update' 'Instalado' '-> Desinstalar' $how; return
    }
    Get-Process -Name 'MicrosoftEdgeUpdate*' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    # El desinstalador oficial solo actúa si ya no gestiona ningún producto
    if (-not $webview -and -not (Test-Path $EdgeProducts[0].Exe) -and (Test-Path $exe)) {
        Start-Process -FilePath $exe -ArgumentList '/uninstall' -Wait -WindowStyle Hidden; Start-Sleep -Seconds 2
    }
    try {
        if (Test-Path $dir) {
            # Forzado: tareas, servicios y archivos. Se conservan HKLM\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients,
            # que WebView2 usa para localizar su versión instalada.
            Get-ScheduledTask -TaskPath '\' -ErrorAction SilentlyContinue | Where-Object TaskName -like 'MicrosoftEdgeUpdateTask*' |
                Unregister-ScheduledTask -Confirm:$false -ErrorAction SilentlyContinue
            foreach ($s in 'edgeupdate', 'edgeupdatem') { if (Test-Path -LiteralPath "$SvcRoot\$s") { & sc.exe delete $s | Out-Null } }
            Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction Stop
        }
        $State.Win32 += 'Edge Update'
        Add-Result $block.Id 'Programa' 'Edge Update' 'Instalado' '-> Desinstalar' 'OK'
    } catch { Add-Result $block.Id 'Programa' 'Edge Update' 'Instalado' 'ERROR' $_.Exception.Message }
    Save-State
}
#endregion

#region restauración
function Invoke-Restore($path) {
    $s = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    Write-Info "Restaurando desde $path" Cyan
    foreach ($x in @($s.Services)) {
        if (-not (Test-Path -LiteralPath "$SvcRoot\$($x.Name)")) { Write-Info "  Servicio $($x.Name): ya no existe (se reinstala con su programa)" Yellow; continue }
        try { Set-ItemProperty -LiteralPath "$SvcRoot\$($x.Name)" -Name Start -Value ([int]$x.Start) -Type DWord -ErrorAction Stop
              if ($x.Delayed) { Set-ItemProperty -LiteralPath "$SvcRoot\$($x.Name)" -Name DelayedAutostart -Value ([int]$x.Delayed) -Type DWord }
              Write-Info "  Servicio $($x.Name) -> $($StartName[[int]$x.Start])" }
        catch { Write-Info "  ERROR servicio $($x.Name): $($_.Exception.Message)" Red }
    }
    foreach ($x in @($s.Registry)) {
        try {
            $val = $x.Value; if ($x.Type -eq 'Binary') { $val = [byte[]]@($x.Value) }
            if ($x.Existed) { New-ItemProperty -LiteralPath $x.Path -Name $x.Name -Value $val -PropertyType $x.Type -Force | Out-Null }
            else { Remove-ItemProperty -LiteralPath $x.Path -Name $x.Name -ErrorAction SilentlyContinue }
            Write-Info "  Registro $($x.Path)\$($x.Name)"
        } catch { Write-Info "  ERROR registro $($x.Path)\$($x.Name): $($_.Exception.Message)" Red }
    }
    foreach ($x in @($s.Tasks)) {
        if ($x.State -eq 'Disabled') { continue }
        try { Enable-ScheduledTask -TaskPath $x.TaskPath -TaskName $x.TaskName -ErrorAction Stop | Out-Null; Write-Info "  Tarea $($x.TaskPath)$($x.TaskName)" }
        catch { Write-Info "  ERROR tarea $($x.TaskName): $($_.Exception.Message)" Red }
    }
    foreach ($x in @($s.RunEntries)) {
        try { New-ItemProperty -LiteralPath $x.Path -Name $x.Name -Value $x.Value -PropertyType String -Force | Out-Null; Write-Info "  Inicio $($x.Name)" }
        catch { Write-Info "  ERROR inicio $($x.Name)" Red }
    }
    foreach ($f in @($s.Features)) {
        try { Enable-WindowsOptionalFeature -Online -FeatureName $f -NoRestart -All -WarningAction SilentlyContinue -ErrorAction Stop | Out-Null; Write-Info "  Característica $f" }
        catch { Write-Info "  ERROR característica ${f}: $($_.Exception.Message)" Red }
    }
    foreach ($c in @($s.Capabilities)) {
        try { Add-WindowsCapability -Online -Name $c -ErrorAction Stop | Out-Null; Write-Info "  Capacidad $c" }
        catch { Write-Info "  ERROR capacidad ${c} (requiere Internet/Windows Update): $($_.Exception.Message)" Red }
    }
    if (@($s.Appx).Count -or @($s.Win32).Count) {
        Write-Info "`nNo se reinstalan automáticamente (usa winget si las necesitas):" Yellow
        @($s.Appx)  | ForEach-Object { Write-Info "  App: $($_.Name)" Yellow }
        @($s.Win32) | ForEach-Object { Write-Info "  Programa: $_" Yellow }
        Write-Info '  Edge: winget install Microsoft.Edge | WebView2 (+ Edge Update): winget install Microsoft.EdgeWebView2Runtime' Yellow
    }
    if (@($s.Paths).Count) {
        Write-Info "`nCarpetas borradas (no se pueden recuperar):" Yellow
        @($s.Paths) | ForEach-Object { Write-Info "  $($_.Path) ($($_.MB) MB)" Yellow }
    }
    if (@($s.DriverPackages).Count) {
        Write-Info "`nPaquetes de drivers quitados (vuelven con Windows Update o el soporte de HP):" Yellow
        @($s.DriverPackages) | ForEach-Object { Write-Info "  $_" Yellow }
    }
    Write-Info "`nRestauración terminada. Reinicia el equipo." Green
}
#endregion

#region principal
New-Item -ItemType Directory -Force $LogDir, $BackupDir | Out-Null

if ($Measure) { Get-Measurement | Format-List; return }

if ($Restore) {
    if (-not $IsAdmin) { throw "La restauración requiere administrador: sudo powershell -NoProfile -ExecutionPolicy Bypass -File `"$ScriptPath`" -Restore <state.json>" }
    Start-Transcript -Path (Join-Path $LogDir "restore-$Stamp.log") | Out-Null
    try { Invoke-Restore $Restore } finally { Stop-Transcript | Out-Null }
    return
}

if ($List) {
    $Config.Blocks | ForEach-Object { [pscustomobject]@{ Bloque = $_.Id; PorDefecto = $_.Default; Descripcion = $_.Description } } | Format-Table -AutoSize -Wrap
    return
}

$known = @($Config.Blocks | ForEach-Object { $_.Id })
if ($Blocks) {
    $bad = @($Blocks | Where-Object { $known -notcontains $_ })
    if ($bad.Count) { throw "Bloques desconocidos: $($bad -join ', '). Disponibles: $($known -join ', ')" }
    $selected = @($Config.Blocks | Where-Object { $Blocks -contains $_.Id -or $_.Id -eq 'Keep' })
} else {
    $selected = @($Config.Blocks | Where-Object { $_.Default })
}

if ($Apply -and -not $IsAdmin) {
    throw "Aplicar cambios requiere administrador: sudo powershell -NoProfile -ExecutionPolicy Bypass -File `"$ScriptPath`" -Apply"
}

$modeTxt = 'SIMULACIÓN (no se cambia nada)'; if ($Apply) { $modeTxt = 'APLICAR' }
Write-Info "== Clean11 | modo: $modeTxt | admin: $IsAdmin | bloques: $(($selected | ForEach-Object { $_.Id }) -join ', ')" Cyan
$before = Get-Measurement
Write-Info ("Ahora: {0} procesos ({1} svchost), {2} servicios en ejecución, {3} GB de RAM en uso" -f $before.Procesos, $before.Svchost, $before.Servicios, $before.RAMenUsoGB)

if ($Apply) {
    Start-Transcript -Path (Join-Path $LogDir "apply-$Stamp.log") | Out-Null
    $runDir = Join-Path $BackupDir $Stamp
    New-Item -ItemType Directory -Force $runDir | Out-Null
    $StateFile = Join-Path $runDir 'state.json'
    $State.Meta = @{ Fecha = (Get-Date).ToString('s'); Bloques = @($selected | ForEach-Object { $_.Id }); Antes = $before }
    Save-State
    if (-not $SkipRestorePoint) {
        Write-Info 'Activando Protección del sistema en C: y creando punto de restauración...' Cyan
        try {
            Enable-ComputerRestore -Drive "$env:SystemDrive\"
            # Sin esto Windows solo permite un punto cada 24 h y las ejecuciones repetidas fallarían
            New-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' -Name SystemRestorePointCreationFrequency -Value 0 -PropertyType DWord -Force | Out-Null
            Checkpoint-Computer -Description "Clean11 $Stamp" -RestorePointType MODIFY_SETTINGS
            Write-Info 'Punto de restauración creado.' Green
        } catch {
            Stop-Transcript | Out-Null
            throw "No se pudo crear el punto de restauración ($($_.Exception.Message)). Usa -SkipRestorePoint si quieres seguir sin él."
        }
    }
}

try {
    $defenderFailures = @()
    foreach ($block in $selected) {
        Write-Info "-- Bloque $($block.Id): $($block.Description)" DarkCyan
        if ($block.Special -eq 'Defender' -and -not (Test-DefenderReady $block)) { continue }
        if ($block.Special -eq 'EdgeRemoval') { Invoke-EdgeRemoval $block }
        Invoke-ServiceItems    $block $Config.Protected ([ref]$defenderFailures)
        Invoke-TaskItems       $block
        Invoke-RegistryItems   $block
        Invoke-RunEntryItems   $block
        Invoke-FeatureItems    $block
        Invoke-CapabilityItems $block
        Invoke-AppxItems       $block
        Invoke-Win32Items      $block
        if ($block.Products -contains 'EdgeUpdate') { Remove-EdgeUpdate $block }
        Invoke-DriverPackageItems $block
        Invoke-PathItems       $block
    }
    if ($Apply -and $defenderFailures.Count) {
        Write-Info "`nDefender protegió $($defenderFailures.Count) servicio(s): $($defenderFailures -join ', '). Desactívalos a mano en modo seguro." Yellow
    }
} finally {
    $view = $Results | Where-Object { $_.Accion -notin 'Ya correcto', 'Omitido' }
    $view | Format-Table Bloque, Tipo, Elemento, Actual, Accion, Detalle -AutoSize -Wrap | Out-String -Width 230 | Write-Host
    $sum = $Results | Group-Object Accion | Sort-Object Count -Descending | ForEach-Object { "$($_.Name): $($_.Count)" }
    Write-Info ("Resumen -> " + ($sum -join ' | ')) Cyan
    $kind = 'plan'; if ($Apply) { $kind = 'apply' }
    $csv = Join-Path $LogDir "$kind-$Stamp.csv"
    $Results | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding UTF8
    Write-Info "Detalle completo (incluye omitidos y ya correctos): $csv"
    if ($Apply -and $script:RestartExplorer) {
        # Matarlo (no cerrarlo) evita que guarde su estado en memoria; Windows lo vuelve a abrir solo con el valor nuevo
        Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    }
    if ($Apply) {
        Save-State
        Write-Info "Estado previo guardado en: $StateFile" Green
        Write-Info "Para revertir: sudo powershell -NoProfile -ExecutionPolicy Bypass -File `"$ScriptPath`" -Restore `"$StateFile`"" Green
        Write-Info "REINICIA el equipo para que los cambios surtan efecto. Después mide con: .\$(Split-Path -Leaf $ScriptPath) -Measure" Yellow
        Stop-Transcript | Out-Null
    }
}
#endregion
#endregion
