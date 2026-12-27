
param(
    [ValidateSet("watch")]
    [string]$Action = "watch"
)

$ErrorActionPreference = "Stop"

# Runtime files shared with Jenkins through Docker Compose.
$RuntimeDirectory = Join-Path $PSScriptRoot "..\.deployops-runtime"
$SignalFile = Join-Path $RuntimeDirectory "successful-build.txt"
$StateFile = Join-Path $RuntimeDirectory "last-processed-build.txt"
$StopFile = Join-Path $RuntimeDirectory "stop-watcher"
$WatcherPidFile = Join-Path $RuntimeDirectory "watcher.pid"
$PortForwardPidFile = Join-Path $RuntimeDirectory "frontend-port-forward.pid"

# Separate logs for stdout and stderr.
$PortForwardStdoutLog = Join-Path $RuntimeDirectory "frontend-port-forward.stdout.log"
$PortForwardStderrLog = Join-Path $RuntimeDirectory "frontend-port-forward.stderr.log"

$KubectlContext = "kind-deployops"
$Namespace = "career-canvas-local"
$LocalPort = 8080
$ApplicationUrl = "http://localhost:8080"

function Stop-FrontendPortForward {
    if (-not (Test-Path $PortForwardPidFile)) {
        return
    }

    $savedPid = (Get-Content $PortForwardPidFile -Raw -ErrorAction SilentlyContinue).Trim()

    if ($savedPid -match '^\d+$') {
        $process = Get-Process -Id ([int]$savedPid) -ErrorAction SilentlyContinue

        if ($process -and $process.ProcessName -match '^kubectl$') {
            Write-Host "Stopping watcher-owned frontend port-forward..."
            Stop-Process -Id ([int]$savedPid) -Force
        }
    }

    Remove-Item $PortForwardPidFile -Force -ErrorAction SilentlyContinue
}

function Start-FrontendPortForward {
    # If this watcher already owns a live port-forward, reuse it.
    if (Test-Path $PortForwardPidFile) {
        $savedPid = (Get-Content $PortForwardPidFile -Raw).Trim()

        if ($savedPid -match '^\d+$') {
            $ownedProcess = Get-Process -Id ([int]$savedPid) -ErrorAction SilentlyContinue

            if ($ownedProcess -and $ownedProcess.ProcessName -match '^kubectl$') {
                Write-Host "Watcher-owned frontend port-forward is already running."
                return
            }
        }

        Remove-Item $PortForwardPidFile -Force -ErrorAction SilentlyContinue
    }

    # Never take over a port owned by another application.
    $existing = Get-NetTCPConnection -LocalPort $LocalPort `
        -State Listen -ErrorAction SilentlyContinue

    if ($existing) {
        throw "Port $LocalPort is already occupied by another process. The watcher will not interfere with it."
    }

    Write-Host "Starting frontend port-forward..."

    $process = Start-Process -FilePath "kubectl.exe" `
        -ArgumentList @(
            "--context", $KubectlContext,
            "port-forward",
            "-n", $Namespace,
            "svc/frontend",
            "${LocalPort}:80"
        ) `
        -RedirectStandardOutput $PortForwardStdoutLog `
        -RedirectStandardError $PortForwardStderrLog `
        -PassThru `
        -WindowStyle Hidden

    Set-Content -Path $PortForwardPidFile -Value $process.Id

    # Wait until the frontend health endpoint responds.
    for ($i = 1; $i -le 30; $i++) {
        Start-Sleep -Seconds 1

        $process.Refresh()

        if ($process.HasExited) {
            throw "Frontend port-forward exited unexpectedly. Check the stdout and stderr logs in .deployops-runtime."
        }

        try {
            $response = Invoke-WebRequest `
                -Uri "$ApplicationUrl/health" `
                -UseBasicParsing `
                -TimeoutSec 2

            if ($response.StatusCode -eq 200) {
                Write-Host "Frontend is responding at $ApplicationUrl"
                return
            }
        }
        catch {
            # Keep waiting while the port-forward and frontend become ready.
        }
    }

    throw "Frontend did not become healthy within 30 seconds."
}

try {
    New-Item -ItemType Directory -Force -Path $RuntimeDirectory | Out-Null

    # Record this watcher process.
    Set-Content -Path $WatcherPidFile -Value $PID

    # Remove a stale stop request from a previous session.
    Remove-Item $StopFile -Force -ErrorAction SilentlyContinue

    # Do not reopen the browser for an old success signal on startup.
    if ((Test-Path $SignalFile) -and -not (Test-Path $StateFile)) {
        $initialSignal = Get-Content $SignalFile -ErrorAction SilentlyContinue

        if ($initialSignal -match '^(\d+)\|') {
            Set-Content -Path $StateFile -Value $Matches[1]
        }
    }

    Write-Host "DeployOps watcher started."
    Write-Host "Monitoring Jenkins success signals..."
    Write-Host "Application URL: $ApplicationUrl"

    while (-not (Test-Path $StopFile)) {
        if (Test-Path $SignalFile) {
            $signal = Get-Content $SignalFile -ErrorAction SilentlyContinue

            if ($signal -match '^(\d+)\|(.+)$') {
                $buildNumber = $Matches[1]
                $jobName = $Matches[2]

                $lastProcessed = ""

                if (Test-Path $StateFile) {
                    $lastProcessed = (Get-Content $StateFile -Raw).Trim()
                }

                if ($buildNumber -ne $lastProcessed) {
                    Write-Host "New successful build detected: $jobName #$buildNumber"

                    try {
                        Start-FrontendPortForward

                        # Record the build before opening the browser.
                        Set-Content -Path $StateFile -Value $buildNumber

                        Start-Process $ApplicationUrl

                        Write-Host "Opened Career Canvas after successful deployment."
                    }
                    catch {
                        Write-Warning "Could not open Career Canvas: $_"
                    }
                }
            }
        }

        Start-Sleep -Seconds 3
    }
}
finally {
    Stop-FrontendPortForward

    Remove-Item $WatcherPidFile -Force -ErrorAction SilentlyContinue

    Write-Host "DeployOps watcher stopped."
}