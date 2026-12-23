<#
b64_encode.ps1 - split a file into base64 chunks for pasting into Kali (Guacamole).
Run on Windows. Kali side: b64_recv.sh

Examples:
  powershell -ExecutionPolicy Bypass -File .\b64_encode.ps1 -Path .\PrintSpoofer64.exe
  powershell -ExecutionPolicy Bypass -File .\b64_encode.ps1 -Path .\nc.exe -ChunkKB 30
  powershell -ExecutionPolicy Bypass -File .\b64_encode.ps1 -Path .\nc.exe -NoClip
  powershell -ExecutionPolicy Bypass -File .\b64_encode.ps1 -Bootstrap
#>
[CmdletBinding()]
param(
    [string]$Path,
    [int]$ChunkKB = 60,
    [string]$OutDir,
    [switch]$NoClip,
    [switch]$Bootstrap
)

$ErrorActionPreference = 'Stop'

# default: b64parts folder in the current directory
if (-not $OutDir) { $OutDir = Join-Path (Get-Location).Path 'b64parts' }

if ($Bootstrap) {
    $recv = Join-Path $PSScriptRoot 'b64_recv.sh'
    if (-not (Test-Path -LiteralPath $recv)) { throw "b64_recv.sh not found next to this script" }
    $txt = [IO.File]::ReadAllText($recv).Replace("`r`n", "`n")
    Set-Clipboard -Value $txt
    Write-Host "b64_recv.sh is in the clipboard (LF line endings)."
    Write-Host "On Kali paste it with:  cat > b64_recv.sh << 'EOF'  then paste, Enter, EOF, Enter"
    Write-Host "Then run:               chmod +x b64_recv.sh"
    return
}

if ([string]::IsNullOrWhiteSpace($Path)) { throw "Use -Path <file>, or -Bootstrap to copy the Kali receiver." }
if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "File not found: $Path" }
if ($ChunkKB -lt 1) { throw "ChunkKB must be at least 1." }

$full  = (Resolve-Path -LiteralPath $Path).Path
$name  = Split-Path -Leaf $full
$bytes = [IO.File]::ReadAllBytes($full)
$hash  = (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash.ToLower()

# chunk size must be a multiple of 3 bytes so the base64 chunks join without padding
$chunk = $ChunkKB * 1024
$chunk = $chunk - ($chunk % 3)

if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Force -Path $OutDir | Out-Null }
Get-ChildItem -LiteralPath $OutDir -Filter 'part_*.b64' -ErrorAction SilentlyContinue | Remove-Item -Force

$total = [int][math]::Max(1, [math]::Ceiling($bytes.Length / $chunk))
for ($i = 0; $i -lt $total; $i++) {
    $start = $i * $chunk
    $len   = [math]::Min($chunk, $bytes.Length - $start)
    $seg   = New-Object byte[] $len
    [Array]::Copy($bytes, $start, $seg, 0, $len)
    $b64 = [Convert]::ToBase64String($seg, [Base64FormattingOptions]::InsertLineBreaks)
    [IO.File]::WriteAllText((Join-Path $OutDir ('part_{0:D3}.b64' -f $i)), $b64)
}

[IO.File]::WriteAllLines((Join-Path $OutDir 'manifest.txt'), [string[]]@(
    "file=$name",
    "size=$($bytes.Length)",
    "sha256=$hash",
    "parts=$total",
    "chunk_kb=$ChunkKB"
))

Write-Host ""
Write-Host "File   : $name ($($bytes.Length) bytes)"
Write-Host "SHA256 : $hash"
Write-Host "Parts  : $total   folder: $OutDir"
Write-Host "Kali   : ./b64_recv.sh -o $name -s $hash"
Write-Host ""

if ($NoClip) {
    Write-Host "NoClip: copy the part files from the folder yourself."
    return
}

for ($i = 0; $i -lt $total; $i++) {
    $pf = Join-Path $OutDir ('part_{0:D3}.b64' -f $i)
    Set-Clipboard -Value ([IO.File]::ReadAllText($pf))
    $n = $i + 1
    if ($i -lt $total - 1) {
        [void](Read-Host "[part $n/$total] in clipboard. Paste into the Kali receiver, then press Enter here for the next part")
    } else {
        [void](Read-Host "[part $n/$total] in clipboard. Paste it into the Kali receiver, then press Enter here")
    }
}
Write-Host "All parts sent. On Kali, type: done"
