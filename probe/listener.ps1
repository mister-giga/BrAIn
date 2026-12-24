param([string]$Dir)
$ErrorActionPreference = 'Continue'
$log = 'C:\probe\listener.txt'
function Log($m) { Add-Content -LiteralPath $log -Value $m }
$keep = @()
function Listen-Unix($path) {
  try {
    New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
    $s = [System.Net.Sockets.Socket]::new([System.Net.Sockets.AddressFamily]::Unix, [System.Net.Sockets.SocketType]::Stream, [System.Net.Sockets.ProtocolType]::Unspecified)
    $s.Bind([System.Net.Sockets.UnixDomainSocketEndPoint]::new($path)); $s.Listen(16)
    Log "listener: unix OK $path"; return $s
  } catch { Log "listener: unix FAIL $path : $($_.Exception.Message)" }
}
$keep += Listen-Unix (Join-Path $Dir 'x.sock')
$keep += Listen-Unix 'C:\probe\sock\x.sock'
$keep += Listen-Unix (Join-Path $env:TEMP 'BrainProbe\x.sock')
$keep += Listen-Unix (Join-Path $env:USERPROFILE '.brainprobe\x.sock')
try { $keep += [System.IO.Pipes.NamedPipeServerStream]::new('BrainProbePipe', [System.IO.Pipes.PipeDirection]::InOut, 10, [System.IO.Pipes.PipeTransmissionMode]::Byte, [System.IO.Pipes.PipeOptions]::Asynchronous); Log 'listener: pipe OK' } catch { Log "listener: pipe FAIL $($_.Exception.Message)" }
try { $t = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0); $t.Start(); $keep += $t; Set-Content C:\probe\port.txt $t.LocalEndpoint.Port; Log "listener: tcp OK $($t.LocalEndpoint.Port)" } catch { Log "listener: tcp FAIL $($_.Exception.Message)" }
try { $keep += [System.IO.MemoryMappedFiles.MemoryMappedFile]::CreateNew('Local\BrainProbeMap', 256); Log 'listener: map OK' } catch { Log "listener: map FAIL $($_.Exception.Message)" }
try { $keep += [System.Threading.Mutex]::new($true, 'Local\BrainProbeMutex'); Log 'listener: mutex OK' } catch { Log "listener: mutex FAIL $($_.Exception.Message)" }
Log 'listener: READY'
Start-Sleep -Seconds 420
