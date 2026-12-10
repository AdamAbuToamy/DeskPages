$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
Add-Type -Path (Join-Path $root 'Native/DeskPagesFileAttributes.cs')
$temp=Join-Path ([IO.Path]::GetTempPath()) ('dp-fresh-attributes-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $temp|Out-Null
try{
 $file=Join-Path $temp ('item-'+[char]0x05D0+'.txt');[IO.File]::WriteAllText($file,'safe bytes');$hash=(Get-FileHash $file).Hash
 foreach($flags in @([IO.FileAttributes]::Normal,([IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System),[IO.FileAttributes]::ReadOnly)){
  [IO.File]::SetAttributes($file,$flags)
  if([DeskPagesFileAttributes]::Read($file) -ne [int][IO.File]::GetAttributes($file)){throw 'Fresh Win32 attributes differ from current NTFS metadata'}
 }
 if((Get-FileHash $file).Hash -ne $hash){throw 'Metadata verification changed file bytes'}
 if([DeskPagesFileAttributes]::Read((Join-Path $temp 'missing.txt')) -ne -1 -or [DeskPagesFileAttributes]::Read((Join-Path $temp 'missing\item.txt')) -ne -1){throw 'Missing file/directory did not use the missing result'}
 $failed=$false;try{$null=[DeskPagesFileAttributes]::Read((Join-Path $temp 'bad<name'))}catch{$failed=$true}
 if(-not $failed){throw 'A non-missing filesystem error was silently skipped'}
 $failed=$false;try{$null=[DeskPagesFileAttributes]::Read($file+[char]0+'suffix')}catch{$failed=$true}
 if(-not $failed){throw 'Embedded-null path was truncated'}
 . (Join-Path $root 'StateEngine.ps1');. (Join-Path $root 'Layouts.ps1')
 $script:DpState=[PSCustomObject]@{Items=@([PSCustomObject]@{Path=$file;Page=1});SystemIconBackup=@()}
 Assert-DpPageView 1 @([PSCustomObject]@{Key=$file}) -VerifyPhysical
 $failed=$false;try{Assert-DpPageView 2 @() -VerifyPhysical}catch{$failed=$_.ToString().Contains('Physical file visibility')}
 if(-not $failed){throw 'Native attribute path bypassed target visibility enforcement'}
 $failed=$false;try{Assert-DpPageView 1 @()}catch{$failed=$_.ToString().Contains('Page view is incomplete')}
 if(-not $failed){throw 'Native attribute path bypassed Explorer membership enforcement'}
 Write-Host 'PASS: real Unicode NTFS metadata, immediate changed-bit detection, missing-file/directory handling, non-missing error rejection and unchanged bytes.'
}finally{Remove-Item -LiteralPath $temp -Recurse -Force}
