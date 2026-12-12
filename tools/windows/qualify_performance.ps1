param(
    [Parameter(Mandatory)][string]$GameDirectory,
    [Parameter(Mandatory)][ValidateSet('x64','arm64')][string]$Architecture,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [Parameter(Mandatory)][string]$PowerMode
)
$ErrorActionPreference = 'Stop'
$cpu = [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
if ($cpu.ToLowerInvariant() -ne $Architecture) { throw "Run on the intended native $Architecture PC." }
$gamePath = (Resolve-Path $GameDirectory).Path
$exe = Join-Path $gamePath 'TramSimAngers2027.exe'
if (!(Test-Path $exe -PathType Leaf)) { throw "Game executable missing." }
$out = New-Item -ItemType Directory -Force $OutputDirectory
$id = 'pc_' + [Guid]::NewGuid().ToString('N')
$run = New-Item -ItemType Directory (Join-Path $out.FullName $id)
$isArm = $Architecture -eq 'arm64'
$size = if ($isArm) { '1920x1080' } else { '2560x1440' }
$renderer = 'forward_plus'
$driver = if ($isArm) { 'd3d12' } else { 'vulkan' }
$profile = if ($isArm) { 'performance' } else { 'ultra' }
$engineArchitecture = if ($isArm) { 'arm64' } else { 'x86_64' }
$target = if ($isArm) { 45 } else { 60 }
$low = if ($isArm) { 30 } else { 45 }
$requestFile = Join-Path $run.FullName 'request.json'
$phases = @('dense_driving','free_camera','night','rain','terminus')
$request = @{schema_version=1; run_id=$id; request_id=$id; network='res://data/free/angers.json';
    phase_seconds=360; phases=$phases; desktop_profile=$profile; seed=7; warmup_frames=10;
    gpu_timing=$true; view_distance=400; power_mode=$PowerMode}
[IO.File]::WriteAllText($requestFile, ($request | ConvertTo-Json), (New-Object Text.UTF8Encoding($false)))
$log = Join-Path $run.FullName 'game.log'
# Use the renderer and graphics driver selected by the installed package.
$flags = @('--windowed','--resolution',$size,'--max-fps','120','--log-file',('"' + $log + '"'),
    '--', ('"--perf-request=' + $requestFile + '"'))
$proc = Start-Process -FilePath $exe -WorkingDirectory $gamePath -ArgumentList $flags -PassThru
if (!$proc.WaitForExit(2400000)) { $proc.Kill(); throw "Qualification exceeded 40 minutes. See $log" }
if ($proc.ExitCode -ne 0) { throw "Game exited with code $($proc.ExitCode). See $log" }
$prefix = Join-Path ([Environment]::GetFolderPath('ApplicationData')) "TramSimAngers2027\benchmarks\$id"
if (!(Test-Path "$prefix.json" -PathType Leaf) -or !(Test-Path "$prefix.csv" -PathType Leaf)) {
    throw "The game did not finish writing its report. See $log"
}
Copy-Item "$prefix.json","$prefix.csv" $run.FullName
$r = Get-Content "$prefix.json" -Raw | ConvertFrom-Json
$gpu = @(Get-CimInstance Win32_VideoController | Select-Object Name, DriverVersion)
$pc = Get-CimInstance Win32_ComputerSystem | Select-Object Manufacturer, Model, TotalPhysicalMemory
$actual = $r.measurements.gameplay
$completed = @($r.events | Where-Object { $_.status -eq 'completed' -and $_.phase -in $phases })
$resolution = if ($isArm) { '(1920, 1080)' } else { '(2560, 1440)' }
$valid = ($r.status -eq 'completed' -and $completed.Count -eq 5 -and $actual.seconds -ge 1770 -and
    $r.metadata.display_driver -and $r.metadata.display_driver -ne 'headless' -and
    $r.metadata.os -eq 'Windows' -and $r.metadata.architecture -eq $engineArchitecture -and
    $r.metadata.rendering_method -eq $renderer -and $r.metadata.rendering_driver -eq $driver -and
    $r.metadata.visual_profile -eq $profile -and
    $r.metadata.output_resolution -eq $resolution)
$result = @{run=$id; game_version=$r.metadata.build.version; pc=$pc; gpu_drivers=$gpu;
    architecture=$Architecture; engine_architecture=$r.metadata.architecture;
    executable_sha256=(Get-FileHash $exe -Algorithm SHA256).Hash;
    pck_sha256=(Get-FileHash (Join-Path $gamePath 'TramSimAngers2027.pck') -Algorithm SHA256).Hash;
    power_mode=$PowerMode; resolution=$r.metadata.output_resolution; render_scale=$r.metadata.render_scale;
    renderer=$r.metadata.rendering_method; rendering_driver=$r.metadata.rendering_driver;
    profile=$r.metadata.visual_profile; expected_renderer=$renderer; expected_rendering_driver=$driver; expected_profile=$profile;
    evidence_complete=$valid; average_fps=$actual.mean_fps; one_percent_low_fps=$actual.one_percent_low_fps;
    peak_frame_ms=$actual.worst_frame_ms; frames_over_50_ms=$actual.frames_over_50_ms;
    target_mean_fps=$target; target_one_percent_low_fps=$low;
    within_budget=($valid -and $actual.mean_fps -ge $target -and $actual.one_percent_low_fps -ge $low -and $actual.frames_over_50_ms -eq 0)}
$result | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $run.FullName 'qualification.json') -Encoding utf8
$result | Format-List
if (!$valid) { throw "Incomplete capture or display profile mismatch. Review $($run.FullName)." }
if (!$result.within_budget) { throw 'Performance target missed. See qualification.json and per-frame CSV.' }
