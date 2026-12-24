#requires -Version 7.0
<#
Local dev server entry point for the site/ Worker: start / stop / status / restart.

  start    Kill leftovers, make sure the port is free, launch `wrangler dev` detached,
           and wait until the server really accepts connections. On failure the tail
           of the log is printed and the process tree is cleaned up.
  stop     End the whole process tree recorded in .wrangler/dev.pid
           (cmd -> npx -> wrangler -> workerd), then sweep leftovers by project path.
           Nothing outside this project is touched.
  status   Show pid file state, port listener, and any project processes still alive.
  restart  stop, then start.

Notes:
  - Requires PowerShell 7 (pwsh).
  - If you interrupt `start` with Ctrl+C, the detached dev tree may keep running.
    Run `stop` afterwards to clean it up.
  - Use -Fresh to wipe the local R2 state before starting (each comparison run
    should start from an empty bucket).

Examples:
  pwsh -File site/scripts/dev.ps1 start
  pwsh -File site/scripts/dev.ps1 stop
  pwsh -File site/scripts/dev.ps1 status
  # mock GitHub for sync tests, fresh local R2 state, separate port:
  pwsh -File site/scripts/dev.ps1 start -Port 8793 -Fresh -Var GITHUB_API:http://127.0.0.1:8799,GITHUB_REPO:x/y
#>
[CmdletBinding()]
param(
	[Parameter(Position = 0)]
	[ValidateSet('start', 'stop', 'status', 'restart')]
	[string]$Action = 'start',

	[ValidateRange(1024, 65535)]
	[int]$Port = 8787,

	# Local R2 state dir, relative to site/. Different ports can use different dirs.
	[string]$Persist = '.wrangler/state-dev',

	# Wipe the state dir before starting.
	[switch]$Fresh,

	# Extra --var pairs for the Worker, comma separated: KEY:VALUE,KEY2:VALUE2
	[string[]]$Var = @(),

	[int]$TimeoutSeconds = 90
)

$ErrorActionPreference = 'Stop'

$SiteRoot = $PSScriptRoot | Split-Path -Parent | Resolve-Path
$WranglerDir = Join-Path $SiteRoot 'node_modules\wrangler'
$WorkerdDir = Join-Path $SiteRoot 'node_modules\@cloudflare'
$StateDir = Join-Path $SiteRoot '.wrangler'
$PidFile = Join-Path $StateDir 'dev.pid'
$LogFile = Join-Path $StateDir 'dev.log'

# ---------------------------------------------------------------------------
# Helpers

function Get-ProjectRuntime {
	# Only processes started from this project's node_modules (wrangler cli, workerd).
	@(
		Get-CimInstance Win32_Process | Where-Object {
			$_.ProcessId -ne $PID -and $_.CommandLine -and (
				$_.CommandLine -like "*$WranglerDir*" -or
				$_.CommandLine -like "*$WorkerdDir*"
			)
		}
	)
}

function Get-PortListeners([int]$p) {
	# netstat is fast (~50 ms); Get-NetTCPConnection takes 1+ seconds per call.
	$rows = & cmd.exe /d /c 'netstat -ano -p tcp' 2>$null
	$ids = foreach ($line in $rows) {
		if ($line -match "^\s*TCP\s+\S+:$p\s+\S+\s+LISTENING\s+(\d+)\s*$") { [int]$Matches[1] }
	}
	@($ids | Select-Object -Unique)
}

function Get-ProcessLabel([int]$procId) {
	$p = Get-CimInstance Win32_Process -Filter "ProcessId=$procId" -ErrorAction SilentlyContinue
	if (-not $p) { return "(pid $procId)" }
	$line = "$($p.Name)($procId)"
	if ($p.CommandLine) {
		$cmd = $p.CommandLine
		if ($cmd.Length -gt 110) { $cmd = $cmd.Substring(0, 110) + '...' }
		$line += ' ' + $cmd
	}
	return $line
}

function Stop-Tree([int]$procId) {
	# taskkill /T also ends children (cmd -> npx -> wrangler -> workerd).
	& taskkill.exe /PID $procId /T /F 2>$null | Out-Null
}

# ---------------------------------------------------------------------------
# Actions

function Invoke-Stop {
	$killed = 0

	# 1) End the tree recorded in the pid file.
	if (Test-Path $PidFile) {
		try {
			$saved = Get-Content $PidFile -Raw | ConvertFrom-Json
			if ($saved.pid -and (Get-Process -Id ([int]$saved.pid) -ErrorAction SilentlyContinue)) {
				Stop-Tree ([int]$saved.pid)
				$killed++
			}
		} catch {}
		Remove-Item $PidFile -Force -ErrorAction SilentlyContinue
	}

	# 2) Sweep leftovers by project path (pid file lost, interrupted run, old versions).
	Start-Sleep -Milliseconds 300
	foreach ($p in (Get-ProjectRuntime)) {
		Stop-Tree ([int]$p.ProcessId)
		$killed++
	}

	# 3) Wait until processes are gone and file handles are released.
	for ($i = 0; $i -lt 20; $i++) {
		if ((Get-ProjectRuntime).Count -eq 0) { break }
		Start-Sleep -Milliseconds 250
	}

	if ($killed -gt 0) {
		Write-Host "Stopped ($killed process(es) ended)."
	} else {
		Write-Host 'Nothing to stop.'
	}
}

function Invoke-Start {
	Invoke-Stop

	# 1) The port must be really free. Report who holds it instead of guessing.
	$owners = Get-PortListeners $Port
	if ($owners.Count -gt 0) {
		Write-Host "Port $Port is already in use:" -ForegroundColor Red
		foreach ($o in $owners) { Write-Host ('  ' + (Get-ProcessLabel $o)) }
		Write-Host 'Pick another port (-Port <n>) or stop the owner first.'
		exit 1
	}

	# 2) Prepare state dir. Delete the old log first so stale "Ready on" lines
	#    can never be mistaken for the current run.
	$persistFull = if ([System.IO.Path]::IsPathRooted($Persist)) { $Persist } else { Join-Path $SiteRoot $Persist }
	if ($Fresh -and (Test-Path $persistFull)) {
		try {
			Remove-Item $persistFull -Recurse -Force
		} catch {
			Write-Host "Cannot remove $persistFull (files still in use?). Run 'stop' first." -ForegroundColor Red
			exit 1
		}
	}
	New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
	Remove-Item $LogFile, $PidFile -Force -ErrorAction SilentlyContinue

	# 3) Build the command line and start detached (cmd is the tree root for /T).
	$devArgs = "wrangler dev --port $Port --persist-to $persistFull"
	foreach ($v in $Var) {
		foreach ($pair in ($v -split ',')) {
			$pair = $pair.Trim()
			if ($pair) { $devArgs += " --var $pair" }
		}
	}
	$env:WRANGLER_SEND_METRICS = 'false'
	$inner = "npx $devArgs > $LogFile 2>&1"
	$proc = Start-Process -FilePath 'cmd.exe' -ArgumentList '/d', '/c', $inner `
		-WorkingDirectory $SiteRoot -WindowStyle Hidden -PassThru

	@{ pid = $proc.Id; port = $Port; startedAt = (Get-Date).ToString('o') } |
		ConvertTo-Json | Set-Content -Path $PidFile -Encoding utf8NoBOM
	Write-Host "Starting (pid $($proc.Id), up to $TimeoutSeconds s)..."

	# 4) Wait for BOTH: the log says ready AND this project's workerd owns the port.
	$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
	$ready = $false
	$exited = $false
	while ((Get-Date) -lt $deadline) {
		if (-not (Get-Process -Id $proc.Id -ErrorAction SilentlyContinue)) {
			$exited = $true
			break
		}
		$text = if (Test-Path $LogFile) { [string](Get-Content $LogFile -Raw -ErrorAction SilentlyContinue) } else { '' }
		if ($text -match "Ready on http://127\.0\.0\.1:$Port") {
			foreach ($o in (Get-PortListeners $Port)) {
				$pc = Get-CimInstance Win32_Process -Filter "ProcessId=$o" -ErrorAction SilentlyContinue
				if ($pc -and $pc.CommandLine -like "*$WorkerdDir*") { $ready = $true; break }
			}
			if ($ready) { break }
		}
		Start-Sleep -Milliseconds 300
	}

	if (-not $ready) {
		if ($exited) {
			Write-Host 'Start failed: process exited early. Log tail:' -ForegroundColor Red
		} else {
			Write-Host "Timed out after $TimeoutSeconds s waiting for readiness. Log tail:" -ForegroundColor Red
		}
		if (Test-Path $LogFile) { Get-Content $LogFile -Tail 25 | Write-Host }
		Invoke-Stop | Out-Null
		exit 1
	}

	Write-Host "Ready: http://127.0.0.1:$Port  (pid $($proc.Id), log $LogFile)" -ForegroundColor Green
}

function Show-Status {
	$verified = $false
	$savedPort = 0
	if (Test-Path $PidFile) {
		try {
			$saved = Get-Content $PidFile -Raw | ConvertFrom-Json
			if ($saved.pid -and (Get-Process -Id ([int]$saved.pid) -ErrorAction SilentlyContinue)) {
				Write-Host "Running: pid $($saved.pid), port $($saved.port), started $($saved.startedAt)"
				$verified = $true
				if ($saved.port) { $savedPort = [int]$saved.port }
			} else {
				Write-Host 'Pid file exists but the process is gone (interrupted run? run stop to clean up).'
			}
		} catch {
			Write-Host 'Pid file is corrupt (run stop to clean up).'
		}
	} else {
		Write-Host 'No pid file (not started by this script, or already stopped).'
	}

	# Check the port from the pid file when there is one, otherwise the -Port argument.
	$checkPorts = @($Port)
	if ($savedPort -and $savedPort -ne $Port) { $checkPorts += $savedPort }
	foreach ($cp in $checkPorts) {
		foreach ($l in (Get-PortListeners $cp)) {
			Write-Host "Listener on port ${cp}: $(Get-ProcessLabel $l)"
		}
	}

	$left = Get-ProjectRuntime
	if ($left.Count -gt 0) {
		Write-Host 'Project wrangler/workerd processes:'
		foreach ($p in $left) { Write-Host ('  ' + (Get-ProcessLabel ([int]$p.ProcessId))) }
	} elseif (-not $verified) {
		Write-Host 'No dev processes for this project.'
	}
}

# ---------------------------------------------------------------------------

switch ($Action) {
	'stop' { Invoke-Stop }
	'status' { Show-Status }
	'restart' { Invoke-Stop; Invoke-Start }
	default { Invoke-Start }
}
