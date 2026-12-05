$ErrorActionPreference='Stop'
if($env:OS -ne 'Windows_NT'){Write-Host 'SKIP: worker DPI context requires Windows.';return}
$root=Split-Path $PSScriptRoot -Parent
$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs=& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if(-not $vs){throw 'Snapshot worker validation requires Visual Studio C++ tools.'}
$temp=Join-Path ([IO.Path]::GetTempPath()) ('dp-worker-dpi-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp | Out-Null
try{
 $exe=Join-Path $temp 'Worker.exe';$cmd=Join-Path $temp 'build.cmd'
 $lines=@('@echo off',('call "'+(Join-Path $vs 'Common7/Tools/VsDevCmd.bat')+'" -arch=x64 -host_arch=x64 >nul'),('cd /d "'+$temp+'"'),('cl /nologo /std:c++17 /EHsc /O2 "'+(Join-Path $root 'Native/Compositor/Test-SnapshotWorkerWindows.cpp')+'" /Fe:"'+$exe+'" /link user32.lib'),'exit /b %errorlevel%')
 [IO.File]::WriteAllLines($cmd,$lines,[Text.UTF8Encoding]::new($false))
 & $env:ComSpec /d /c $cmd
 if($LASTEXITCODE -ne 0){throw 'Snapshot worker fixture did not compile.'}
 & $exe
 if($LASTEXITCODE -ne 0){throw 'Snapshot worker did not adopt the required physical-pixel context.'}
}finally{Remove-Item -LiteralPath $temp -Recurse -Force}
