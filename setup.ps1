# One-time setup for Windows 10/11.
# Run from the clip-it folder in PowerShell:
#   powershell -ExecutionPolicy Bypass -File .\setup.ps1
# (ASCII-only on purpose: Windows PowerShell 5.1 misreads UTF-8 scripts without a BOM.)
$ErrorActionPreference = "Continue"
Set-Location $PSScriptRoot

# Marker that stays on disk unless setup reaches the very end, so an interrupted run (antivirus, Ctrl+C, crash)
# can never look like a successful one: 'reels doctor' reports it and /make-reels refuses to start.
$Marker = Join-Path $PSScriptRoot ".setup-incomplete"
Set-Content -Path $Marker -Value "setup started $(Get-Date -Format s)" -ErrorAction SilentlyContinue

function Say($m)  { Write-Host "> $m" -ForegroundColor Cyan }
function Fail($m) { Write-Host "X $m" -ForegroundColor Red; exit 1 }
function Has($c)  { [bool](Get-Command $c -ErrorAction SilentlyContinue) }
function Refresh-Path {
  $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" +
              [Environment]::GetEnvironmentVariable("Path", "User")
}
function Winget-Install($id, $name) {
  Say "Installing $name ..."
  winget install -e --id $id --accept-source-agreements --accept-package-agreements
  Refresh-Path
}

# --- system tools (winget) ----------------------------------------------------
if (-not (Has winget)) { Fail "winget not found. Install 'App Installer' from the Microsoft Store, then run setup again." }
if (-not (Has git))    { Winget-Install "Git.Git" "Git for Windows (needed by Claude Code)" }
if (-not (Has ffmpeg)) { Winget-Install "Gyan.FFmpeg" "ffmpeg" }
if (-not (Has node))   { Winget-Install "OpenJS.NodeJS.LTS" "Node.js" }
# Only trust the 'py' launcher: a bare 'python' is often the Microsoft Store placeholder.
if (-not (Has py))     { Winget-Install "Python.Python.3.12" "Python 3.12" }

# yt-dlp now needs a JavaScript runtime (Deno) to solve YouTube's challenges. Not fatal if it fails.
if (-not (Has deno))   { Winget-Install "DenoLand.Deno" "Deno (needed by yt-dlp for YouTube)" }
if (-not (Has deno))   { Write-Host "! Deno not on PATH yet - YouTube downloads may fail until you reopen PowerShell." -ForegroundColor Yellow }

foreach ($tool in "ffmpeg", "node", "py") {
  if (-not (Has $tool)) { Fail "'$tool' is installed but not on PATH yet. Close PowerShell, open a new one, and run setup again." }
}

# --- python env ------------------------------------------------------------------
$PY = ".\.venv\Scripts\python.exe"
if (-not (Test-Path $PY)) {
  Say "Creating Python virtual environment ..."
  foreach ($v in "-3.12", "-3.11", "-3.13", "-3") {
    & py $v -m venv .venv 2>&1 | Out-Null
    if (Test-Path $PY) { break }
  }
}
if (-not (Test-Path $PY)) { Fail "Could not create .venv. Check that Python 3.10+ works: py -3 --version" }

& $PY -m pip install --upgrade pip -q
Say "Installing Python packages (yt-dlp, faster-whisper, OpenCV) - a few minutes ..."
& $PY -m pip install -r requirements.txt -q
if ($LASTEXITCODE -ne 0) { Fail "pip install failed (see the messages above)." }

if (Has nvidia-smi) {
  Say "NVIDIA GPU detected -> installing CUDA libraries for faster-whisper ..."
  & $PY -m pip install -q nvidia-cublas-cu12 "nvidia-cudnn-cu12==9.*"
}

# --- remotion -------------------------------------------------------------------
Say "Installing Remotion (npm) ..."
Push-Location remotion
npm install --no-audit --no-fund --loglevel=error
$npmOk = ($LASTEXITCODE -eq 0)
if ($npmOk) { npx remotion browser ensure }
Pop-Location
if (-not $npmOk) { Fail "npm install failed (see the messages above)." }

# --- assets + check -----------------------------------------------------------------
$env:PYTHONUTF8 = "1"
Say "Downloading fonts + face model ..."
& $PY -m pipeline assets
if ($LASTEXITCODE -ne 0) { Fail "Downloading fonts / the face model failed (see the messages above). Rerun setup." }
Remove-Item $Marker -ErrorAction SilentlyContinue
& $PY -m pipeline doctor
if ($LASTEXITCODE -ne 0) {
  Set-Content -Path $Marker -Value "doctor reported problems" -ErrorAction SilentlyContinue
  Fail "Setup did NOT finish: the check above has problems. Fix the items marked X and rerun setup (or see 'Manual install' in the README)."
}
Say "Setup complete. Run 'claude' in this folder, then:  /make-reels <youtube-url>"
