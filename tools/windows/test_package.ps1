param(
    [Parameter(Mandatory)][string]$Directory,
    [Parameter(Mandatory)][string]$Msi,
    [Parameter(Mandatory)][ValidateSet('x64','arm64')][string]$Architecture,
    [Parameter(Mandatory)][string]$Reports,
    [switch]$RequireLaunchOnFinish
)
$ErrorActionPreference = 'Stop'
$Directory = (Resolve-Path $Directory).Path
$Msi = (Resolve-Path $Msi).Path
New-Item -ItemType Directory -Force $Reports | Out-Null
$Reports = (Resolve-Path $Reports).Path
$expectedOS = if ($Architecture -eq 'arm64') { 'Arm64' } else { 'X64' }
if ([Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString() -ne $expectedOS) {
    throw "The package must be tested on a native $Architecture runner."
}
$com = New-Object -ComObject WindowsInstaller.Installer
$database = $com.OpenDatabase($Msi, 0)
$summary = $database.SummaryInformation(0)
$template = $summary.Property(7)
$expectedTemplate = if ($Architecture -eq 'arm64') { 'Arm64' } else { 'x64' }
if ($template.Split(';')[0] -ne $expectedTemplate) { throw "Wrong MSI platform: $template" }
$view = $database.OpenView('SELECT `File` FROM `File`')
$view.Execute()
$count = 0
while ($null -ne $view.Fetch()) { $count++ }
$payload = @(Get-ChildItem $Directory -Recurse -File)
if ($count -ne $payload.Count) { throw "Incomplete MSI payload: $count records vs $($payload.Count) files." }
$view.Close()
function Read-MsiRow([string]$Query, [int]$Columns) {
    $queryView = $database.OpenView($Query)
    try {
        [void]$queryView.Execute()
        $record = $queryView.Fetch()
        if ($null -ne $record) {
            try {
                for ($column = 1; $column -le $Columns; $column++) { $record.StringData($column) }
            } finally {
                [Runtime.InteropServices.Marshal]::FinalReleaseComObject($record) | Out-Null
            }
        }
    } finally {
        [void]$queryView.Close()
        [Runtime.InteropServices.Marshal]::FinalReleaseComObject($queryView) | Out-Null
    }
}
if ($RequireLaunchOnFinish) {
    $guard = 'UILevel = 5 AND NOT Installed AND NOT REMOVE AND NOT REINSTALL AND NOT PATCH'
    $dialog = @(Read-MsiRow 'SELECT `Condition`, `Sequence` FROM `InstallUISequence` WHERE `Action` = ''TramSimInstallComplete''' 2)
    $adminDialog = @(Read-MsiRow 'SELECT `Sequence` FROM `AdminUISequence` WHERE `Action` = ''TramSimAdminComplete''' 1)
    $checkbox = @(Read-MsiRow 'SELECT `Type`, `Property`, `Attributes` FROM `Control` WHERE `Dialog_` = ''TramSimInstallComplete'' AND `Control` = ''LaunchGame''' 3)
    $show = @(Read-MsiRow 'SELECT `Condition` FROM `ControlCondition` WHERE `Dialog_` = ''TramSimInstallComplete'' AND `Control_` = ''LaunchGame'' AND `Action` = ''Show''' 1)
    $finish = @(Read-MsiRow 'SELECT `Argument`, `Condition`, `Ordering` FROM `ControlEvent` WHERE `Dialog_` = ''TramSimInstallComplete'' AND `Control_` = ''Finish'' AND `Event` = ''DoAction''' 3)
    $close = @(Read-MsiRow 'SELECT `Argument`, `Ordering` FROM `ControlEvent` WHERE `Dialog_` = ''TramSimInstallComplete'' AND `Control_` = ''Finish'' AND `Event` = ''EndDialog''' 2)
    $action = @(Read-MsiRow 'SELECT `Source`, `Target`, `Type` FROM `CustomAction` WHERE `Action` = ''LaunchTramSimApplication''' 3)
    $default = @(Read-MsiRow 'SELECT `Value` FROM `Property` WHERE `Property` = ''TramSimLaunchGame''' 1)
    $choice = @(Read-MsiRow 'SELECT `Value` FROM `CheckBox` WHERE `Property` = ''TramSimLaunchGame''' 1)
    $scheduledUi = @(Read-MsiRow 'SELECT `Action` FROM `InstallUISequence` WHERE `Action` = ''LaunchTramSimApplication''' 1)
    $scheduledExe = @(Read-MsiRow 'SELECT `Action` FROM `InstallExecuteSequence` WHERE `Action` = ''LaunchTramSimApplication''' 1)
    $adminLaunch = @(Read-MsiRow 'SELECT `Control_` FROM `ControlEvent` WHERE `Dialog_` = ''TramSimAdminComplete'' AND `Event` = ''DoAction''' 1)
    if ($dialog.Count -ne 2 -or $dialog[0] -ne 'UILevel = 5' -or [int]$dialog[1] -ne -1 -or
        $adminDialog.Count -ne 1 -or [int]$adminDialog[0] -ne -1 -or $adminLaunch.Count -ne 0) {
        $details = @{ install = $dialog; admin = $adminDialog; adminLaunch = $adminLaunch } | ConvertTo-Json -Compress
        throw "Completion dialogs must run only after success, with no launch action in administrative mode. Rows: $details"
    }
    if ($checkbox.Count -ne 3 -or $checkbox[0] -ne 'CheckBox' -or $checkbox[1] -cne 'TramSimLaunchGame' -or
        ([int]$checkbox[2] -band 1) -or $show.Count -ne 1 -or $show[0] -cne $guard -or
        $default.Count -ne 0 -or $choice.Count -ne 1 -or $choice[0] -ne '1') {
        $details = @{ checkbox = $checkbox; show = $show; default = $default; choice = $choice } | ConvertTo-Json -Compress
        throw "Launch checkbox must be private, unchecked and available only for new interactive installations. Rows: $details"
    }
    if ($finish.Count -ne 3 -or $finish[0] -ne 'LaunchTramSimApplication' -or $finish[1] -cne "$guard AND TramSimLaunchGame = 1" -or $close.Count -ne 2 -or $close[0] -ne 'Return' -or [int]$finish[2] -ge [int]$close[1]) { throw 'Finish must launch only by explicit choice, before it closes the installer.' }
    if ($action.Count -ne 3 -or $action[0] -ne 'INSTALLDIR' -or $action[1] -cne '"[#TramSimExe]"' -or [int]$action[2] -ne (34 -bor 0xc0)) { throw 'Launch must use the exact installed executable and directory with an immediate, asynchronous action.' }
    if ($scheduledUi.Count -or $scheduledExe.Count) { throw 'The launch action must only be invoked by the Finish button.' }
    foreach ($sequence in @('InstallUISequence', 'AdminUISequence')) {
        $cancel = @(Read-MsiRow ('SELECT `Sequence` FROM `{0}` WHERE `Action` = ''UserExit''' -f $sequence) 1)
        $errorDialog = @(Read-MsiRow ('SELECT `Sequence` FROM `{0}` WHERE `Action` = ''FatalError''' -f $sequence) 1)
        if ($cancel.Count -ne 1 -or [int]$cancel[0] -ne -2 -or $errorDialog.Count -ne 1 -or [int]$errorDialog[0] -ne -3) {
            throw "Missing standard cancel or fatal error dialog in $sequence."
        }
    }
}
[Runtime.InteropServices.Marshal]::FinalReleaseComObject($view) | Out-Null
[Runtime.InteropServices.Marshal]::FinalReleaseComObject($summary) | Out-Null
[Runtime.InteropServices.Marshal]::FinalReleaseComObject($database) | Out-Null
[Runtime.InteropServices.Marshal]::FinalReleaseComObject($com) | Out-Null

$id = [Guid]::NewGuid().ToString('N')
$install = Join-Path $env:TEMP "TramSim-installed-$Architecture-$id"
$empty = Join-Path $env:TEMP "TramSim-no-source-$id"
New-Item -ItemType Directory $empty | Out-Null
function Test-Launch([string]$Exe, [string]$Name) {
    $log = Join-Path $Reports "$Name.log"
    # No --main-pack, --path, project source or unsigned launcher. Same adjacent
    # PCK discovery used by a normal double-click; only rendering/audio are dummy.
    $process = Start-Process -FilePath $Exe -WorkingDirectory $empty -PassThru -ArgumentList @(
        '--headless', '--audio-driver', 'Dummy', '--quit-after', '20',
        '--log-file', "`"$log`"", '--', '--windows-package-smoke'
    )
    if (-not $process.WaitForExit(120000)) {
        $process.Kill($true); throw "$Name startup timeout; see $log"
    }
    $process.WaitForExit()
    if ($process.ExitCode -ne 0) { throw "$Name exit code $($process.ExitCode); see $log" }
    $text = Get-Content $log -Raw
    if ($text -notmatch 'WINDOWS_PACKAGE_SMOKE\|ready\|') { throw "$Name did not load the actual game menu." }
    if ($text -match '(?m)SCRIPT ERROR|Parse Error|^ERROR:') { throw "$Name startup errors; see $log" }
}
function Run-Msi([string]$Action, [string]$Name) {
    $log = Join-Path $Reports "$Name-msi.log"
    $arguments = @($Action, "`"$Msi`"", '/qn', '/norestart', '/l*v', "`"$log`"")
    if ($Action -in @('/i','/fvomus')) { $arguments += "INSTALLDIR=`"$install`"" }
    for ($attempt = 0; $attempt -lt 3; $attempt++) {
        $process = Start-Process msiexec.exe -Wait -PassThru -ArgumentList $arguments
        if ($process.ExitCode -ne 1618) { break }
        Start-Sleep -Seconds 5
    }
    if ($process.ExitCode -notin @(0,3010)) { throw "MSI $Name failed: $($process.ExitCode); see $log" }
    if ($RequireLaunchOnFinish -and (Select-String -Path $log -Pattern '(Action start|Doing action|CustomActionSchedule).*LaunchTramSimApplication' -Quiet)) {
        throw "The game launch action ran during quiet $Name; see $log"
    }
}
Test-Launch (Join-Path $Directory 'TramSimFrance.exe') 'portable'
$installed = $false
try {
    Run-Msi '/i' 'install'; $installed = $true
    foreach ($file in $payload) {
        $relative = [IO.Path]::GetRelativePath($Directory, $file.FullName)
        $target = Join-Path $install $relative
        if (-not (Test-Path $target)) { throw "Installed payload missing: $relative" }
        if ((Get-FileHash $target).Hash -ne (Get-FileHash $file.FullName).Hash) { throw "Installed file changed: $relative" }
    }
    $exe = Join-Path $install 'TramSimFrance.exe'
    if ((Get-AuthenticodeSignature $exe).Status -ne 'Valid') { throw 'Installed runtime signature is invalid.' }
    $programs = [Environment]::GetFolderPath([Environment+SpecialFolder]::Programs)
    $shortcut = Join-Path $programs "Tram Sim France\Tram Sim France ($($Architecture.ToUpperInvariant())).lnk"
    if (-not (Test-Path -LiteralPath $shortcut -PathType Leaf)) { throw 'Installed Start menu shortcut is missing.' }
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut($shortcut)
    try {
        $shortcutTarget = [string]$link.TargetPath
        $workingDirectory = [string]$link.WorkingDirectory
        # Windows can store a long path in the link when the runner's TEMP uses an 8.3 alias.
        if ($shortcutTarget) { $shortcutTarget = [IO.Path]::GetFullPath($shortcutTarget) }
        if ($workingDirectory) { $workingDirectory = [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($workingDirectory)) }
        $expectedTarget = [IO.Path]::GetFullPath($exe)
        $expectedDirectory = [IO.Path]::GetFullPath($install)
        if ($shortcutTarget -ne $expectedTarget -or $workingDirectory -ne $expectedDirectory) {
            throw "Start menu shortcut target '$shortcutTarget' (expected '$expectedTarget'), working directory '$workingDirectory' (expected '$expectedDirectory')."
        }
    } finally {
        [Runtime.InteropServices.Marshal]::FinalReleaseComObject($link) | Out-Null
        [Runtime.InteropServices.Marshal]::FinalReleaseComObject($shell) | Out-Null
    }
    Test-Launch $exe 'installed'
    # Repair/reinstall is a frequent source of mid-installation MSI failures.
    Run-Msi '/fvomus' 'reinstall'
    Run-Msi '/x' 'uninstall'; $installed = $false
    if (Test-Path $exe) { throw 'MSI uninstall left the installed executable.' }
    if (Test-Path -LiteralPath $shortcut) { throw 'MSI uninstall left the Start menu shortcut.' }
    @{
        architecture = $Architecture; native_os = $expectedOS; msi_template = $template
        payload_files = $count; portable_boot = 'passed'; installation = 'passed'
        installed_boot = 'passed'; reinstall = 'passed'; uninstall = 'passed'
        start_menu_shortcut = 'target and working directory verified; shortcut removed on uninstall'
        finish_launch = if ($RequireLaunchOnFinish) { 'MSI UI conditions verified; quiet operations did not launch' } else { 'not requested' }
        signature_after_install = 'Valid'; rendering_test = 'headless; physical GPU not tested'
        smart_app_control_policy_tested = $false
    } | ConvertTo-Json | Set-Content (Join-Path $Reports 'package-validation.json') -Encoding utf8
} finally {
    if ($installed) {
        $cleanup = Start-Process msiexec.exe -Wait -PassThru -ArgumentList @('/x', "`"$Msi`"", '/qn', '/norestart')
    }
    Remove-Item $empty -Force -Recurse
}
