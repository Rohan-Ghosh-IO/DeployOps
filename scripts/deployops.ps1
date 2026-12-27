param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("start", "stop", "status")]
    [string]$Action
)

$ErrorActionPreference = "Stop"

$KindContainer = "deployops-control-plane"
$JenkinsContainer = "deployops-jenkins"
$KubectlContext = "kind-deployops"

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

        Write-Host "`nDeployOps started successfully."
        Write-Host "Jenkins: http://localhost:8081"
    }

    "stop" {
        Write-Host "`nStopping DeployOps..."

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
    }
}
