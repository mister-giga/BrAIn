$ErrorActionPreference = 'Stop'
$probe = 'C:\probe'
New-Item -ItemType Directory -Force $probe, "$probe\sock" | Out-Null
Copy-Item "$PSScriptRoot\inner.ps1", "$PSScriptRoot\listener.ps1" $probe
$dir = Join-Path $env:LOCALAPPDATA 'BrainProbe'
New-Item -ItemType Directory -Force $dir | Out-Null
Set-Content (Join-Path $dir 'existing.txt') 'made outside'
$pwsh = (Get-Command pwsh).Source
"OS: $((Get-CimInstance Win32_OperatingSystem).Caption) $([Environment]::OSVersion.Version)  pwsh: $pwsh"
reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock" /t REG_DWORD /f /v AllowDevelopmentWithoutDevLicense /d 1 | Out-Null
reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock" /t REG_DWORD /f /v AllowAllTrustedApps /d 1 | Out-Null

Start-Process $pwsh -ArgumentList '-NoProfile', '-File', "$probe\listener.ps1", '-Dir', "`"$dir`"" -WindowStyle Hidden
for ($i = 0; $i -lt 60; $i++) { if ((Test-Path "$probe\listener.txt") -and (Select-String -Path "$probe\listener.txt" -Pattern 'READY' -Quiet)) { break }; Start-Sleep -Milliseconds 500 }
Get-Content "$probe\listener.txt"

'--- control: not packaged'
& $pwsh -NoProfile -File "$probe\inner.ps1" -Out "$probe\out-plain.txt" -Dir $dir -Tag plain
Get-Content "$probe\out-plain.txt"

Add-Type -AssemblyName System.Drawing
function Make-Package($name, [bool]$unvirtualized) {
  $root = "$probe\pkg-$name"
  New-Item -ItemType Directory -Force $root | Out-Null
  $bmp = New-Object System.Drawing.Bitmap 150, 150
  $bmp.Save("$root\logo.png", [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
  Copy-Item "$env:SystemRoot\System32\cmd.exe" "$root\host.exe"
  $extraNs = ''; $extraProps = ''; $extraCaps = ''; $ignorable = 'uap rescap'
  if ($unvirtualized) {
    $extraNs = 'xmlns:desktop6="http://schemas.microsoft.com/appx/manifest/desktop/windows10/6"'
    $extraProps = '<desktop6:FileSystemWriteVirtualization>disabled</desktop6:FileSystemWriteVirtualization><desktop6:RegistryWriteVirtualization>disabled</desktop6:RegistryWriteVirtualization>'
    $extraCaps = '<rescap:Capability Name="unvirtualizedResources"/>'
    $ignorable = 'uap rescap desktop6'
  }
  @"
<?xml version="1.0" encoding="utf-8"?>
<Package xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10"
  xmlns:uap="http://schemas.microsoft.com/appx/manifest/uap/windows10"
  xmlns:rescap="http://schemas.microsoft.com/appx/manifest/foundation/windows10/restrictedcapabilities" $extraNs
  IgnorableNamespaces="$ignorable">
  <Identity Name="$name" Publisher="CN=BrainProbe" Version="1.0.0.0" ProcessorArchitecture="x64"/>
  <Properties>
    <DisplayName>$name</DisplayName>
    <PublisherDisplayName>BrainProbe</PublisherDisplayName>
    <Logo>logo.png</Logo>
    $extraProps
  </Properties>
  <Dependencies>
    <TargetDeviceFamily Name="Windows.Desktop" MinVersion="10.0.17763.0" MaxVersionTested="10.0.26100.0"/>
  </Dependencies>
  <Resources><Resource Language="en-us"/></Resources>
  <Applications>
    <Application Id="App" Executable="host.exe" EntryPoint="Windows.FullTrustApplication">
      <uap:VisualElements DisplayName="$name" Description="$name" BackgroundColor="transparent" Square150x150Logo="logo.png" Square44x44Logo="logo.png"/>
    </Application>
  </Applications>
  <Capabilities><rescap:Capability Name="runFullTrust"/>$extraCaps</Capabilities>
</Package>
"@ | Set-Content -Encoding UTF8 "$root\AppxManifest.xml"
  Add-AppxPackage -Register "$root\AppxManifest.xml"
  (Get-AppxPackage -Name $name).PackageFamilyName
}

foreach ($v in @(@{ n = 'BrainProbeVirt'; u = $false }, @{ n = 'BrainProbeUnvirt'; u = $true })) {
  "--- packaged: $($v.n) (write virtualization disabled: $($v.u))"
  try {
    $pfn = Make-Package $v.n $v.u
    "family: $pfn"
    $out = "$probe\out-$($v.n).txt"
    Invoke-CommandInDesktopPackage -PackageFamilyName $pfn -AppId App -Command $pwsh -Args "-NoProfile -File $probe\inner.ps1 -Out $out -Dir `"$dir`" -Tag $($v.n)" -PreventBreakaway
    for ($i = 0; $i -lt 120; $i++) { if ((Test-Path $out) -and (Select-String -Path $out -Pattern '^DONE' -Quiet)) { break }; Start-Sleep -Milliseconds 500 }
    if (Test-Path $out) { Get-Content $out } else { 'no output from inside the package' }
  } catch { "FAILED: $($_.Exception.Message)" }
}
'--- real %LOCALAPPDATA%\BrainProbe as seen from outside'
Get-ChildItem $dir -Force | ForEach-Object { "{0}  {1}  {2}" -f $_.Mode, $_.Length, $_.Name }
Get-Content (Join-Path $dir 'existing.txt')
'--- redirected copies under Packages'
Get-ChildItem "$env:LOCALAPPDATA\Packages\BrainProbe*" -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { $_.FullName -match 'BrainProbe\\(newfile|newdir|in-|existing)' -or $_.Name -match '^(newfile|newdir|in-|existing)' } | ForEach-Object { $_.FullName }
