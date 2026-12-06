
$ErrorActionPreference = "Stop"

$Source = "D:\Development\Career Canvas\Career_Canvas-Project"
$DeployOps = "D:\Development\DeployOps"
$Context = Join-Path $DeployOps ".build-context"

Write-Host "Preparing Career Canvas Docker build context..."

# Verify required source files
$RequiredFiles = @(
    "package.json",
    "package-lock.json",
    "backend\index.js",
    "frontend\package.json",
    "frontend\package-lock.json"
)

foreach ($File in $RequiredFiles) {
    if (-not (Test-Path (Join-Path $Source $File))) {
        throw "Required file missing: $File"
    }
}

# Recreate temporary context
if (Test-Path $Context) {
    Remove-Item $Context -Recurse -Force
}

New-Item -ItemType Directory -Force -Path $Context | Out-Null

# Copy root dependency manifests
Copy-Item "$Source\package.json" $Context
Copy-Item "$Source\package-lock.json" $Context

# Copy backend source, excluding local dependencies and secrets
robocopy "$Source\backend" "$Context\backend" /E `
    /XD node_modules .git `
    /XF .env .env.* *.log

if ($LASTEXITCODE -ge 8) {
    throw "Backend source copy failed."
}

# Copy frontend source, excluding local dependencies and build output
robocopy "$Source\frontend" "$Context\frontend" /E `
    /XD node_modules dist .git `
    /XF .env .env.* *.log

if ($LASTEXITCODE -ge 8) {
    throw "Frontend source copy failed."
}

# Copy DeployOps-owned API entrypoint
Copy-Item "$DeployOps\docker\career-canvas\backend-entrypoint.js" $Context

# Copy Docker ignore rules into the build-context root
Copy-Item "$DeployOps\docker\career-canvas\.dockerignore" $Context

# Copy Nginx configuration
Copy-Item "$DeployOps\docker\career-canvas\nginx.conf" $Context

Write-Host "`nBuild context prepared successfully."
Write-Host "Location: $Context"

Write-Host "`nContext directories:"
Get-ChildItem $Context -Directory | Select-Object Name

Write-Host "`nContext root files:"
Get-ChildItem $Context -File | Select-Object Name
