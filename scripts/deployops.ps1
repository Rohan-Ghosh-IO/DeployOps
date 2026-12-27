
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("start", "stop", "status")]
    [string]$Action
)

$ErrorActionPreference = "Stop"

$KindContainer = "deployops-control-plane"
$JenkinsContainer = "deployops-jenkins"
$KubectlContext = "kind-deployops"

$RuntimeDirectory = Join-Path $PSScriptRoot "..\.deployops-runtime"
$WatcherScript = Join-Path $PSScriptRoot "watch-deployops.ps1"
$WatcherPidFile = Join-Path $RuntimeDirectory "watcher.pid"
$StopFile = Join-Path $RuntimeDirectory "stop-watcher"

function Get-ContainerState {
    param([string]$Name)

    $state = docker inspect --format '{{.State.Status}}' $Name 2>$null

    if ($LASTEXITCODE -ne 0) {
        throw "Container '$Name' was not found."
    }

    return $state.Trim()
}

function Start-ContainerIfStopped {
    param([string]$Name)

    $state = Get-ContainerState -Name $Name

    if ($state -ne "running") {
        Write-Host "Starting $Name ..."
        docker start $Name | Out-Null

        if ($LASTEXITCODE -ne 0) {
            throw "Failed to start $Name."
        }
    }
    else {
        Write-Host "$Name is already running."
    }
}

function Start-DeployOpsWatcher {
    New-Item -ItemType Directory -Force -Path $RuntimeDirectory | Out-Null

    if (Test-Path $WatcherPidFile) {
        $savedPid = (Get-Content $WatcherPidFile -Raw).Trim()

        if ($savedPid -match '^\d+$') {
            $existing = Get-Process -Id ([int]$savedPid) -ErrorAction SilentlyContinue

            if ($existing -and $existing.ProcessName -match '^powershell$|^pwsh$') {
                Write-Host "DeployOps watcher is already running (PID $savedPid)."
                return
            }
        }
    }

    Remove-Item $StopFile -Force -ErrorAction SilentlyContinue

    Write-Host "Starting DeployOps watcher..."

    $watcher = Start-Process -FilePath "powershell.exe" `
        -ArgumentList @(
            "-NoProfile",
            "-ExecutionPolicy", "Bypass",
            "-File", "`"$WatcherScript`""
        ) `
        -PassThru `
        -WindowStyle Hidden

    Write-Host "Watcher process launched (PID $($watcher.Id))."
}

function Stop-DeployOpsWatcher {
    if (-not (Test-Path $WatcherPidFile)) {
        Write-Host "No watcher PID file found."
        return
    }

    $savedPid = (Get-Content $WatcherPidFile -Raw).Trim()

    if ($savedPid -match '^\d+$') {
        $watcher = Get-Process -Id ([int]$savedPid) -ErrorAction SilentlyContinue

        if ($watcher) {
            Write-Host "Requesting watcher shutdown..."
            New-Item -ItemType File -Force -Path $StopFile | Out-Null

            # Give the watcher time to stop its owned port-forward.
            for ($i = 1; $i -le 15; $i++) {
                Start-Sleep -Seconds 1

                if (-not (Get-Process -Id ([int]$savedPid) -ErrorAction SilentlyContinue)) {
                    break
                }
            }

            if (Get-Process -Id ([int]$savedPid) -ErrorAction SilentlyContinue) {
                Write-Warning "Watcher did not exit gracefully. Stopping its process."
                Stop-Process -Id ([int]$savedPid) -Force
            }
        }
    }

    Remove-Item $WatcherPidFile -Force -ErrorAction SilentlyContinue
    Remove-Item $StopFile -Force -ErrorAction SilentlyContinue
}

switch ($Action) {
    "start" {
        Write-Host "`nStarting DeployOps..."

        Start-ContainerIfStopped -Name $KindContainer

        Write-Host "Waiting for KIND node readiness..."

        $ready = $false

        for ($i = 1; $i -le 60; $i++) {
            $nodeStatus = kubectl --context $KubectlContext get nodes `
                --no-headers 2>$null

            if ($LASTEXITCODE -eq 0 -and $nodeStatus -match '\sReady\s') {
                $ready = $true
                break
            }

            Start-Sleep -Seconds 2
        }

        if (-not $ready) {
            throw "KIND node did not become Ready within 120 seconds."
        }

        Start-ContainerIfStopped -Name $JenkinsContainer

        Start-Sleep -Seconds 5
        Start-DeployOpsWatcher

        Write-Host "`nDeployOps started successfully."
        Write-Host "Jenkins: http://localhost:8081"
        Write-Host "Career Canvas: http://localhost:8080 (opens after a new successful build)"
    }

    "stop" {
        Write-Host "`nStopping DeployOps..."

        Stop-DeployOpsWatcher

        $jenkinsState = Get-ContainerState -Name $JenkinsContainer
        if ($jenkinsState -eq "running") {
            docker stop $JenkinsContainer | Out-Null

            if ($LASTEXITCODE -ne 0) {
                throw "Failed to stop Jenkins."
            }
        }

        $kindState = Get-ContainerState -Name $KindContainer
        if ($kindState -eq "running") {
            docker stop $KindContainer | Out-Null

            if ($LASTEXITCODE -ne 0) {
                throw "Failed to stop KIND."
            }
        }

        Write-Host "`nDeployOps stopped. Persistent data was preserved."
    }

    "status" {
        Write-Host "`n=== DeployOps Runtime Status ==="

        foreach ($name in @($KindContainer, $JenkinsContainer)) {
            $state = Get-ContainerState -Name $name
            Write-Host ("{0}: {1}" -f $name, $state)
        }

        Write-Host "`n=== KIND Node Status ==="
        kubectl --context $KubectlContext get nodes 2>$null

        Write-Host "`n=== Jenkins Volume ==="
        docker volume inspect deployops-jenkins-home `
            --format '{{.Name}}'

        Write-Host "`n=== Windows Watcher ==="
        if (Test-Path $WatcherPidFile) {
            $savedPid = (Get-Content $WatcherPidFile -Raw).Trim()
            $watcher = Get-Process -Id ([int]$savedPid) -ErrorAction SilentlyContinue

            if ($watcher) {
                Write-Host "Watcher: Running (PID $savedPid)"
            }
            else {
                Write-Host "Watcher: Not running (stale PID file)"
            }
        }
        else {
            Write-Host "Watcher: Not running"
        }
    }
}
