$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'StateEngine.ps1')
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'Layouts.ps1')
Add-Type @'
public class ViewKey {public string Key;}
public static class OriginalDesktopReader {public static ViewKey[] Icons;public static ViewKey[] Read(object unused){return Icons;}}
'@
$root=Join-Path ([IO.Path]::GetTempPath()) ('dp-verified-refresh-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root|Out-Null
try{
 $a=Join-Path $root 'a.txt';$b=Join-Path $root 'b.txt';[IO.File]::WriteAllText($a,'a');[IO.File]::WriteAllText($b,'b')
 [IO.File]::SetAttributes($a,([IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System))
 $script:DpState=[PSCustomObject]@{Items=@([PSCustomObject]@{Path=$a;Page=1},[PSCustomObject]@{Path=$b;Page=2});SystemIconBackup=@()}
 $script:refreshes=0;$script:reject=$false
 function Refresh-DpDesktop {if($script:reject){throw 'Fixture refresh failure'};$script:refreshes++;[OriginalDesktopReader]::Icons=@([ViewKey]@{Key=$b})}
 [OriginalDesktopReader]::Icons=@([ViewKey]@{Key=$b})
 if(-not(Update-DpTargetView 2) -or $script:refreshes -ne 0){throw 'A fully verified target was rebuilt unnecessarily'}
 [OriginalDesktopReader]::Icons=@([ViewKey]@{Key=$a})
 if((Update-DpTargetView 2) -or $script:refreshes -ne 1){throw 'A stale view did not use the original refresh fallback'}
 [IO.File]::SetAttributes($a,[IO.FileAttributes]::Normal)
 if((Update-DpTargetView 2) -or $script:refreshes -ne 2){throw 'Matching icon keys bypassed physical attribute verification'}
 $script:reject=$true;$failed=$false
 try{$null=Update-DpTargetView 2}catch{$failed=$_.ToString().Contains('Fixture refresh failure')}
 if(-not $failed){throw 'Refresh failure was swallowed'}
 Write-Host 'PASS: ready target avoids full refresh; stale membership or wrong physical attributes use refresh; refresh failures propagate. Temporary NTFS files and controlled Explorer adapter.'
}finally{Remove-Item -LiteralPath $root -Recurse -Force}
