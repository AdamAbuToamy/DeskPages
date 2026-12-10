$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot -Parent
. (Join-Path $base 'StateEngine.ps1');. (Join-Path $base 'Layouts.ps1')
$root=Join-Path ([IO.Path]::GetTempPath()) ('dp-combined-view-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
try{
 $a=Join-Path $root 'a.txt';$b=Join-Path $root 'b.txt';[IO.File]::WriteAllText($a,'a');[IO.File]::WriteAllText($b,'b')
 $script:DpState=[PSCustomObject]@{Items=@([PSCustomObject]@{Path=$a;Page=1},[PSCustomObject]@{Path=$b;Page=2});SystemIconBackup=@()}
 $icons=@([PSCustomObject]@{Key=$a})
 $rejected=$false;try{Assert-DpPageView 1 $icons -VerifyPhysical}catch{$rejected=$_.ToString().Contains('Physical file visibility')}
 if(-not $rejected){throw 'Correct icon keys concealed incorrect physical visibility'}
 [IO.File]::SetAttributes($b,([IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System))
 Assert-DpPageView 1 $icons -VerifyPhysical
 $rejected=$false;try{Assert-DpPageView 1 @($icons+[PSCustomObject]@{Key=$b}) -VerifyPhysical}catch{$rejected=$true}
 if(-not $rejected){throw 'Correct attributes concealed another page in Explorer'}
 [IO.File]::SetAttributes($b,[IO.FileAttributes]::Hidden)
 $rejected=$false;try{Assert-DpPageView 1 $icons -VerifyPhysical}catch{$rejected=$_.ToString().Contains('Physical file visibility')}
 if(-not $rejected){throw 'Missing protected System bit was accepted'}
 [IO.File]::SetAttributes($b,[IO.FileAttributes]::Normal);Remove-Item -LiteralPath $b
 Assert-DpPageView 1 $icons -VerifyPhysical
 if([IO.File]::ReadAllText($a) -ne 'a'){throw 'Validation mutated file data'}
 function Test-DpItemVisible {param($Entry,$Page)return $false}
 Assert-DpPageView 1 @()
 function Test-DpItemVisible {param($Entry,$Page)return $true}
 Assert-DpPageView 1 $icons -VerifyPhysical
 $failed=$false;try{Assert-DpPageView 1 @()}catch{$failed=$_.ToString().Contains('Page view is incomplete')}
 if(-not $failed){throw 'A fresh verification pass retained a stale visibility-policy binding'}
 Write-Host 'PASS: combined validation independently rejects wrong attributes, leaked Explorer membership and a missing System bit; correct/missing files remain accepted. Temporary files only.'
}finally{Remove-Item -LiteralPath $root -Recurse -Force}
