$ErrorActionPreference = 'Stop'
node Windows/build.mjs
if ($LASTEXITCODE) {throw "HTML build failed"}
$version = '1.0.3537.50'
nuget install Microsoft.Web.WebView2 -Version $version -NonInteractive -ExcludeVersion -OutputDirectory deps -Source https://api.nuget.org/v3/index.json
if ($LASTEXITCODE) {throw "WebView2 SDK install failed"}
$base = (Resolve-Path 'deps/Microsoft.Web.WebView2').Path
$core = Get-ChildItem "$base/lib" -Recurse -Filter Microsoft.Web.WebView2.Core.dll | Where-Object { $_.Directory.Name -match '^net4' } | Select-Object -First 1 -ExpandProperty FullName
$forms = Join-Path (Split-Path $core) 'Microsoft.Web.WebView2.WinForms.dll'
$loader = "$base/runtimes/win-x64/native/WebView2Loader.dll"
foreach ($path in @($core,$forms,$loader)) { if (!(Test-Path $path)) { throw "SDK missing $path" } }
$csc = & (Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio/Installer/vswhere.exe') -latest -products '*' -find 'MSBuild\**\Bin\Roslyn\csc.exe' | Select-Object -First 1
if (!$csc) { throw 'Roslyn not found' }
Add-Type -AssemblyName System.Drawing
$img=[Drawing.Image]::FromFile((Resolve-Path Auralis/Assets.xcassets/AppIcon.appiconset/Auralis.png).Path)
$icon=[IO.BinaryWriter]::new([IO.File]::Create("$PWD/Auralis.ico"))
$sizes=@(16,24,32,48,64,128,256)
$icon.Write([uint16]0)
$icon.Write([uint16]1)
$icon.Write([uint16]$sizes.Length)
$offset=6+16*$sizes.Length
$all=[IO.MemoryStream]::new()
foreach ($n in $sizes) {
    $bmp=[Drawing.Bitmap]::new($img,$n,$n)
    $stream=[IO.MemoryStream]::new()
    $bmp.Save($stream,[Drawing.Imaging.ImageFormat]::Png)
    $icon.Write([byte]($n%256))
    $icon.Write([byte]($n%256))
    $icon.Write([uint16]0)
    $icon.Write([uint16]1)
    $icon.Write([uint16]32)
    $icon.Write([uint32]$stream.Length)
    $icon.Write([uint32]$offset)
    $offset+=$stream.Length
    $stream.WriteTo($all)
    $stream.Dispose()
    $bmp.Dispose()
}
$icon.Write($all.ToArray())
$icon.Dispose()
$img.Dispose()
$all.Dispose()
$speech=Get-ChildItem "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319", "$env:WINDIR\Microsoft.NET\assembly\GAC_MSIL\System.Speech" -Filter System.Speech.dll -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
if (!$speech) {throw 'System.Speech .NET Framework assembly missing'}
$out='Auralis-5.0.0-Windows.exe'
$flags=@('/nologo','/target:winexe','/platform:x64','/optimize+','/deterministic+','/langversion:latest','/utf8output','/codepage:65001',
    '/win32icon:Auralis.ico','/win32manifest:Windows/app.manifest','/r:System.Windows.Forms.dll','/r:System.Drawing.dll','/r:System.Web.Extensions.dll','/r:System.Core.dll',
    "/r:$core","/r:$forms","/resource:$core,Microsoft.Web.WebView2.Core.dll","/resource:$forms,Microsoft.Web.WebView2.WinForms.dll",
    "/resource:$loader,WebView2Loader.dll",'/resource:Auralis.html,Auralis.html',"/out:$out",'Windows/Program.cs','Windows/MusicIndex.cs','Windows/FolderPicker.cs','Windows/Studio.cs','Windows/OfflineLyrics.cs','Windows/StudioPlus.cs',"/r:$speech",'/resource:AuralisShare.exe,AuralisShare.exe')
& $csc @flags
if ($LASTEXITCODE) {throw "Compile failed"}
Get-FileHash $out -Algorithm SHA256 | ForEach-Object { Write-Output ("AURALIS_SHA256="+$_.Hash) }
