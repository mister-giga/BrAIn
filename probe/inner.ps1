param([string]$Out, [string]$Dir, [string]$Tag)
$ErrorActionPreference = 'Continue'
function Log($m) { Add-Content -LiteralPath $Out -Value $m }
try {
Add-Type @"
using System; using System.Runtime.InteropServices; using System.Text;
public static class Pkg {
  [DllImport("kernel32", CharSet=CharSet.Unicode)] static extern int GetCurrentPackageFullName(ref int len, StringBuilder sb);
  public static string Name(){ int len=0; int rc=GetCurrentPackageFullName(ref len,null); if(rc==15700) return "(none)"; var sb=new StringBuilder(len); rc=GetCurrentPackageFullName(ref len,sb); return rc==0?sb.ToString():"rc="+rc; }
}
"@
Log "package: $([Pkg]::Name())"
} catch { Log "package: ? $($_.Exception.Message)" }
Log "pwsh $($PSVersionTable.PSVersion) LOCALAPPDATA=$env:LOCALAPPDATA TEMP=$env:TEMP"
function Try-Unix($label, $path, [switch]$Bind) {
  try {
    $s = [System.Net.Sockets.Socket]::new([System.Net.Sockets.AddressFamily]::Unix, [System.Net.Sockets.SocketType]::Stream, [System.Net.Sockets.ProtocolType]::Unspecified)
    $ep = [System.Net.Sockets.UnixDomainSocketEndPoint]::new($path)
    if ($Bind) { $s.Bind($ep); $s.Listen(4); Log "$label bind OK $path" } else { $s.Connect($ep); Log "$label connect OK $path" }
    if (-not $Bind) { $s.Dispose() } else { $script:held += $s }
  } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; Log "$label FAIL $path : $($e.GetType().Name) code=$($e.SocketErrorCode) native=$($e.NativeErrorCode) $($e.Message)" }
}
$script:held = @()
Try-Unix 'unix-appdata' (Join-Path $Dir 'x.sock')
Try-Unix 'unix-c-probe' 'C:\probe\sock\x.sock'
Try-Unix 'unix-temp' (Join-Path $env:TEMP 'BrainProbe\x.sock')
Try-Unix 'unix-home' (Join-Path $env:USERPROFILE '.brainprobe\x.sock')
Try-Unix 'unix-appdata' (Join-Path $Dir "in-$Tag.sock") -Bind
Try-Unix 'unix-c-probe' "C:\probe\sock\in-$Tag.sock" -Bind
Try-Unix 'unix-temp' (Join-Path $env:TEMP "BrainProbe\in-$Tag.sock") -Bind
Try-Unix 'unix-home' (Join-Path $env:USERPROFILE ".brainprobe\in-$Tag.sock") -Bind
try { $p = [System.IO.Pipes.NamedPipeClientStream]::new('.', 'BrainProbePipe', [System.IO.Pipes.PipeDirection]::InOut); $p.Connect(3000); Log 'pipe connect OK'; $p.Dispose() } catch { Log "pipe FAIL $($_.Exception.GetType().Name) $($_.Exception.Message)" }
try { $port = [int](Get-Content C:\probe\port.txt); $c = [System.Net.Sockets.TcpClient]::new(); $c.Connect('127.0.0.1', $port); Log "tcp connect OK $port"; $c.Dispose() } catch { Log "tcp FAIL $($_.Exception.Message)" }
try { $m = [System.IO.MemoryMappedFiles.MemoryMappedFile]::OpenExisting('Local\BrainProbeMap'); Log 'map open OK'; $m.Dispose() } catch { Log "map FAIL $($_.Exception.GetType().Name) $($_.Exception.Message)" }
try { $mx = [System.Threading.Mutex]::OpenExisting('Local\BrainProbeMutex'); Log 'mutex open OK'; $mx.Dispose() } catch { Log "mutex FAIL $($_.Exception.GetType().Name) $($_.Exception.Message)" }
try { Set-Content -LiteralPath (Join-Path $Dir "newfile-$Tag.txt") 'x'; Log 'newfile write OK' } catch { Log "newfile FAIL $($_.Exception.Message)" }
try { Add-Content -LiteralPath (Join-Path $Dir 'existing.txt') "appended by $Tag"; Log 'existing append OK' } catch { Log "existing FAIL $($_.Exception.Message)" }
try { New-Item -ItemType Directory -Force (Join-Path $Dir "newdir-$Tag") | Out-Null; Log 'newdir OK' } catch { Log "newdir FAIL $($_.Exception.Message)" }
Log 'DONE'
Start-Sleep -Seconds 20
