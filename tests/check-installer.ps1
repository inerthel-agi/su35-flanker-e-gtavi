$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$source = Join-Path $root 'installer'
$errors = $null
$tokens = $null
[void][System.Management.Automation.Language.Parser]::ParseFile(
    (Join-Path $source 'Install-Su35.ps1'), [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw ($errors -join [Environment]::NewLine) }
[xml]$layout = Get-Content -LiteralPath (Join-Path $source 'Setup.xaml') -Raw -Encoding UTF8
if ($layout.DocumentElement.LocalName -ne 'Window') { throw 'Expected a WPF window' }

# Compile a library with a placeholder hash. No private payload or executable is needed.
$out = Join-Path $root 'out'
[void][IO.Directory]::CreateDirectory($out)
$stamp = Join-Path $out 'TestPayload.cs'
Set-Content -LiteralPath $stamp -Encoding ASCII -Value 'internal static class Payload { internal const string Hash = "test"; }'
$framework = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
$refs = foreach ($lib in 'System.IO.Compression','System.IO.Compression.FileSystem','System.Xaml',
                         'System.Windows.Forms','WPF\PresentationCore','WPF\PresentationFramework','WPF\WindowsBase') {
    "/reference:$framework\$lib.dll"
}
& "$framework\csc.exe" /nologo /target:library /platform:x64 @refs "/out:$out\SetupCheck.dll" "$source\Setup.cs" $stamp
if ($LASTEXITCODE) { throw 'C# compile failed' }
Write-Output 'PASS PowerShell syntax, XAML XML and C# compilation'
