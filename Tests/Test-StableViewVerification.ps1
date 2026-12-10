$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'Layouts.ps1')
Add-Type @'
public static class OriginalDesktopReader {public static int Reads;public static object[] Read(object unused){Reads++;return new object[0];}}
'@
$temp=Join-Path ([IO.Path]::GetTempPath()) ('dp-stable-verify-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp|Out-Null
try{
 $script:DpLayoutStore=$temp;$script:checks=0;$script:physical=0;$script:rejectFirst=$false;$script:rejectFinal=$false
 function Assert-DpPageView {param($Page,$Icons,[switch]$VerifyPhysical)
  $script:checks++;if($VerifyPhysical){$script:physical++;if($script:rejectFinal){throw 'fresh physical failure'}}
  if($script:rejectFirst -and $script:checks -eq 1){throw 'stale first sample'}
 }
 $view=Restore-DpPageLayout 1 -PassThru
 if(-not $view.Verified -or $script:checks -ne 2 -or $script:physical -ne 1 -or [OriginalDesktopReader]::Reads -ne 2){throw 'Stable target repeated a full scan or lost final physical verification'}
 $script:checks=0;$script:physical=0;$script:rejectFirst=$true;[OriginalDesktopReader]::Reads=0
 $view=Restore-DpPageLayout 1 -PassThru
 if([OriginalDesktopReader]::Reads -ne 3 -or $script:physical -ne 1){throw 'An invalid prior sample was accepted as stable'}
 $script:rejectFirst=$false;$script:rejectFinal=$true;$failed=$false
 try{$null=Restore-DpPageLayout 1 -PassThru}catch{$failed=$_.ToString().Contains('fresh physical failure')}
 if(-not $failed){throw 'Fresh final verification failure was hidden'}
 $script:rejectFinal=$false;$script:checks=0
 Restore-DpPageLayout 1
 if($script:checks -ne 2){throw 'Non-rendering restore lost final membership verification'}
 Write-Host 'PASS: two stable reads, two full checks instead of three, fresh final physical verification, invalid prior sample retry and final failure propagation. Controlled Explorer adapter.'
}finally{Remove-Item -LiteralPath $temp -Recurse -Force}
