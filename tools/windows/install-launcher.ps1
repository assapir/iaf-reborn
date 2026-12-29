# Windows: tools/install-launcher.sh's launchers as Start Menu shortcuts, for one game. -Game iaf-reborn (the
# default; run by setup): "Jane's IAF (reborn)" runs iafjets.ps1 with the original icon (converted/icon.png
# of the data folder: IAF_ASSETS_DIR, which setup gives, else assets/; extracted from iafjets.exe); "Jane's IAF
# (reborn) - Setup" runs setup.ps1 with ours (iaf-reborn/setup/icon.png). A shortcut's icon must be an .ico: each PNG
# is wrapped in one (an .ico entry may hold a PNG) in the data folder's converted/.
# -Game modern-iaf (Modern IAF's setup wizard, its Done page): "Modern IAF" runs start-modern-iaf.ps1 and
# "Modern IAF - Setup" runs modern-iaf-setup.ps1, both with modern-iaf/branding/icon.ico (tools/modern-iaf/logo.py).
# -Remove takes the game's shortcuts away. Safe to re-run. ASCII only: Windows PowerShell 5.1 reads a script without a
# BOM as ANSI.
# -Menu: the folder the shortcuts' folder goes into (default: the user's Start Menu programs; with IAF_LAUNCHER_ROOT
# set, as in the tests, its "Start Menu" folder; setup's scratch runs give one under their XDG_DATA_HOME). A failure
# prints its message as the last line (Modern IAF's wizard shows that line).
param(
	[string]$Menu = $(if ($env:IAF_LAUNCHER_ROOT) { Join-Path $env:IAF_LAUNCHER_ROOT 'Start Menu' } else { [Environment]::GetFolderPath('Programs') }),
	[ValidateSet('iaf-reborn', 'modern-iaf')][string]$Game = 'iaf-reborn',
	[switch]$Remove
)
$ErrorActionPreference = 'Stop'
trap { [Console]::Error.WriteLine($_.Exception.Message); exit 1 }
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$dash = [char]0x2014
$assets = if ($env:IAF_ASSETS_DIR) { $env:IAF_ASSETS_DIR } else { Join-Path $root 'assets' }
if ($Game -eq 'modern-iaf') {
	$menu = Join-Path $Menu 'Modern IAF'
	$entries = @(
		@{ Name = 'Modern IAF'; Script = 'start-modern-iaf.ps1'; Ico = 'modern-iaf\branding\icon.ico' },
		@{ Name = "Modern IAF $dash Setup"; Script = 'modern-iaf-setup.ps1'; Ico = 'modern-iaf\branding\icon.ico' })
} else {
	$menu = Join-Path $Menu "Jane's IAF (reborn)"
	$entries = @(
		@{ Name = "Jane's IAF (reborn)"; Script = 'iafjets.ps1'; Icon = (Join-Path $assets 'converted\icon.png') },
		@{ Name = "Jane's IAF (reborn) $dash Setup"; Script = 'setup.ps1'; Icon = (Join-Path $root 'iaf-reborn\setup\icon.png') })
}
if ($Remove) {
	if (Test-Path $menu) { Remove-Item -Recurse -Force $menu }
	Write-Output "removed: $menu"
	exit 0
}
New-Item -ItemType Directory -Force $menu | Out-Null

function Ico([string]$png, [string]$ico) {
	$data = [IO.File]::ReadAllBytes($png)
	$w = [BitConverter]::ToInt32([byte[]]($data[19], $data[18], $data[17], $data[16]), 0)  # IHDR width, big-endian
	$h = [BitConverter]::ToInt32([byte[]]($data[23], $data[22], $data[21], $data[20]), 0)
	$out = [IO.BinaryWriter]::new([IO.File]::Create($ico))
	try {
		$out.Write([uint16]0); $out.Write([uint16]1); $out.Write([uint16]1)  # ICONDIR: reserved, type icon, 1 image
		$out.Write([byte]($w % 256)); $out.Write([byte]($h % 256))  # ICONDIRENTRY: 256 is stored as 0
		$out.Write([byte]0); $out.Write([byte]0); $out.Write([uint16]1); $out.Write([uint16]32)
		$out.Write([uint32]$data.Length); $out.Write([uint32]22)
		$out.Write($data)
	} finally { $out.Close() }
}

$shell = New-Object -ComObject WScript.Shell
foreach ($e in $entries) {
	if ($e.Ico) {
		$ico = Join-Path $root $e.Ico
	} else {
		$ico = Join-Path $assets "converted\$($e.Script -replace '\.ps1$', '').ico"
		Ico $e.Icon $ico
	}
	$lnk = $shell.CreateShortcut((Join-Path $menu "$($e.Name).lnk"))
	$lnk.TargetPath = Join-Path $PSHOME 'powershell.exe'
	$lnk.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $root $e.Script)`""
	$lnk.WorkingDirectory = $root
	$lnk.IconLocation = $ico
	$lnk.WindowStyle = 7  # minimized: the console only shows the build
	$lnk.Save()
	Write-Output "launcher: $($lnk.FullName)"
}
