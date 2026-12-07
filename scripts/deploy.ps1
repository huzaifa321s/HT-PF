$ErrorActionPreference = 'Stop'

$projectPath = 'C:\Websites\HT-PF'
$sourcePath = $PSScriptRoot | Split-Path -Parent
if (-not $sourcePath -or -not (Test-Path (Join-Path $sourcePath 'package.json'))) {
  $sourcePath = $env:GITHUB_WORKSPACE
}

$pm2Home = 'C:\pm2'
$pm2Path = 'C:\pm2\node_modules\.bin\pm2.cmd'
$appName = 'ht-pf-production'
$healthUrl = 'http://127.0.0.1:3001/'

if (-not $sourcePath -or -not (Test-Path (Join-Path $sourcePath 'package.json'))) {
  throw "GitHub Actions checkout was not found at '$sourcePath'."
}
if (-not (Test-Path $pm2Path)) {
  throw "PM2 executable was not found at '$pm2Path'."
}

if ($env:Path -notlike '*C:\Program Files\nodejs*') {
  $env:Path = "C:\Program Files\nodejs;$env:Path"
}

Write-Host "Syncing files from $sourcePath to $projectPath..."
Set-Location $projectPath

# Copy all repository items except .git, node_modules, and .next from checkout to project directory
Get-ChildItem -Path $sourcePath -Exclude '.git', 'node_modules', '.next' | ForEach-Object {
  $target = Join-Path $projectPath $_.Name
  if ($_.PSIsContainer) {
    if (-not (Test-Path $target)) {
      New-Item -ItemType Directory -Path $target -Force | Out-Null
    }
    Copy-Item -Path (Join-Path $_.FullName '*') -Destination $target -Recurse -Force
  } else {
    Copy-Item -Path $_.FullName -Destination $target -Force
  }
}

Write-Host "Installing dependencies..."
& npm.cmd ci --no-audit --no-fund
if ($LASTEXITCODE -ne 0) {
  throw "npm ci failed with exit code $LASTEXITCODE"
}

Write-Host "Building Next.js application..."
& npm.cmd run build
if ($LASTEXITCODE -ne 0) {
  throw "npm run build failed with exit code $LASTEXITCODE"
}

Write-Host "Restarting PM2 app '$appName'..."
$env:PM2_HOME = $pm2Home

$oldErrorAction = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
if (Test-Path variable:PSNativeCommandUseErrorActionPreference) {
  $oldNativePref = $PSNativeCommandUseErrorActionPreference
  $PSNativeCommandUseErrorActionPreference = $false
}

try {
  & cmd.exe /c "`"$pm2Path`" describe $appName >nul 2>nul"
  if ($LASTEXITCODE -eq 0) {
    Write-Host "Restarting existing PM2 app '$appName'..."
    & $pm2Path restart $appName --update-env
  } else {
    Write-Host "PM2 app '$appName' does not exist. Starting it..."
    & $pm2Path start (Join-Path $projectPath 'ecosystem.config.cjs') --update-env
  }
  & $pm2Path save
} finally {
  $ErrorActionPreference = $oldErrorAction
  if (Test-Path variable:PSNativeCommandUseErrorActionPreference) {
    $PSNativeCommandUseErrorActionPreference = $oldNativePref
  }
}

$response = $null
for ($attempt = 1; $attempt -le 12 -and -not $response; $attempt++) {
  try {
    $candidate = Invoke-WebRequest -Uri $healthUrl -UseBasicParsing -TimeoutSec 10 -ErrorAction Stop
    if ($candidate.StatusCode -eq 200) {
      $response = $candidate
      break
    }
  } catch {
    if ($attempt -eq 12) {
      throw "Frontend health check failed after $attempt attempts: $($_.Exception.Message)"
    }
  }
  Start-Sleep -Seconds 5
}

Write-Host "Deployment completed successfully for $appName!"
