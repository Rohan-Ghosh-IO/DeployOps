param(
    [ValidateSet("Preflight", "Export")]
    [string]$Action = "Preflight"
)

$ErrorActionPreference = "Stop"

# Configuration
$Namespace = "mongodb"
$TargetPod = "mongodb-2"
$Database = "test"
$BackupImage = "staylearner/deployops-mongodb-backup:v3"

$Timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
$ArchiveName = "atlas-test-$Timestamp.archive.gz"
$ArchivePath = Join-Path $env:TEMP $ArchiveName

$AtlasUri = $null

try {
    Write-Host "`nDeployOps MongoDB Controlled Sync"
    Write-Host "Action: $Action"

    # Validate required commands
    foreach ($Command in @("docker", "kubectl")) {
        if (-not (Get-Command $Command -ErrorAction SilentlyContinue)) {
            throw "Required command not found: $Command"
        }
    }

    # Validate Docker engine
    docker info *> $null

    if ($LASTEXITCODE -ne 0) {
        throw "Docker engine unavailable."
    }

    # Validate Kubernetes connectivity and target pod
    kubectl get pod $TargetPod -n $Namespace *> $null

    if ($LASTEXITCODE -ne 0) {
        throw "Cannot access MongoDB target pod."
    }

    $PodStatus = kubectl get pod $TargetPod -n $Namespace -o jsonpath='{.status.phase}'

    if ($LASTEXITCODE -ne 0 -or $PodStatus -ne "Running") {
        throw "MongoDB target pod is not Running."
    }

    Write-Host "[PASS] Docker engine available"
    Write-Host "[PASS] Kubernetes connectivity available"
    Write-Host "[PASS] MongoDB target pod is Running"

    # Preflight performs no database changes
    if ($Action -eq "Preflight") {
        Write-Host "`nPreflight completed. No database data changed."
        return
    }

    # Read Atlas URI from clipboard
    Write-Host "`nCopy your NEW Atlas URI to the clipboard."
    Read-Host "Press ENTER here when copied (do not paste the URI)"

    $AtlasUri = (Get-Clipboard -Raw).Trim().Trim([char[]]@('"', "'"))

    if ($AtlasUri -notmatch '^mongodb(\+srv)?://') {
        throw "Invalid URI format. No export was started."
    }

    # Pass credentials through environment variables.
    # Never print the URI or password.
    $env:ATLAS_URI = $AtlasUri
    $env:DATABASE = $Database
    $env:ARCHIVE_NAME = $ArchiveName

    Write-Host "`n[PASS] URI format validated"
    Write-Host "Exporting Atlas database: $Database"

    docker run --rm `
        -e ATLAS_URI `
        -e DATABASE `
        -e ARCHIVE_NAME `
        --volume "${env:TEMP}:/backup" `
        --entrypoint sh `
        $BackupImage `
        -c 'exec mongodump --uri="$ATLAS_URI" --db="$DATABASE" --archive="/backup/$ARCHIVE_NAME" --gzip'

    if ($LASTEXITCODE -ne 0) {
        throw "Atlas export failed. Check connectivity and Atlas permissions."
    }

    # Validate archive
    if (-not (Test-Path $ArchivePath)) {
        throw "Export archive was not created."
    }

    $Archive = Get-Item $ArchivePath

    if ($Archive.Length -le 0) {
        throw "Export archive is empty."
    }

    Write-Host "`n[PASS] Atlas export completed"
    Write-Host "Archive: $ArchivePath"
    Write-Host "Size: $($Archive.Length) bytes"
    Write-Host "EKS database was not modified."
}
catch {
    Write-Host "`n[ERROR] $($_.Exception.Message)" -ForegroundColor Red
    throw
}
finally {
    # Remove credentials from the current PowerShell process
    Remove-Item Env:ATLAS_URI -ErrorAction SilentlyContinue
    Remove-Item Env:DATABASE -ErrorAction SilentlyContinue
    Remove-Item Env:ARCHIVE_NAME -ErrorAction SilentlyContinue

    $AtlasUri = $null
}
