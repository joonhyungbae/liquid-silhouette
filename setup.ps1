# Downloads the third-party TouchDesigner components this project needs into td/.
#   - TouchDesigner MCP (8beeeaaat/touchdesigner-mcp)            -> td/mcp_webserver_base.tox, td/modules/
#   - MediaPipe TouchDesigner (torinmb/mediapipe-touchdesigner)  -> td/mediapipe/toxes/
# Usage:  powershell -ExecutionPolicy Bypass -File setup.ps1
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$td = Join-Path $root 'td'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('liquid-silhouette-setup-' + [Guid]::NewGuid())
New-Item -ItemType Directory -Force $tmp | Out-Null

$MCP_VERSION = 'v2.3.0'
$MEDIAPIPE_VERSION = 'v0.6.1'

if (-not (Test-Path (Join-Path $td 'mcp_webserver_base.tox'))) {
    Write-Host "Downloading TouchDesigner MCP $MCP_VERSION ..."
    $zip = Join-Path $tmp 'mcp.zip'
    Invoke-WebRequest "https://github.com/8beeeaaat/touchdesigner-mcp/releases/download/$MCP_VERSION/touchdesigner-mcp-td.zip" -OutFile $zip
    Expand-Archive $zip -DestinationPath $tmp\mcp -Force
    Copy-Item "$tmp\mcp\*" $td -Recurse -Force   # zip root = import_modules.py, mcp_webserver_base.tox, modules/
}

if (-not (Test-Path (Join-Path $td 'mediapipe\toxes\MediaPipe.tox'))) {
    Write-Host "Downloading MediaPipe TouchDesigner $MEDIAPIPE_VERSION (~180MB) ..."
    $zip = Join-Path $tmp 'mediapipe.zip'
    Invoke-WebRequest "https://github.com/torinmb/mediapipe-touchdesigner/releases/download/$MEDIAPIPE_VERSION/release.zip" -OutFile $zip
    Expand-Archive $zip -DestinationPath $tmp\mp -Force
    New-Item -ItemType Directory -Force (Join-Path $td 'mediapipe') | Out-Null
    Copy-Item "$tmp\mp\toxes" (Join-Path $td 'mediapipe') -Recurse -Force
}

Remove-Item $tmp -Recurse -Force
Write-Host 'Done.'
