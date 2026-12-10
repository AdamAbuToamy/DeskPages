$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot -Parent
. (Join-Path $base 'StateEngine.ps1');. (Join-Path $base 'Layouts.ps1')
Add-Type @'
public class ShellRefreshIcon {public string Key;}
public static class OriginalDesktopReader {public static ShellRefreshIcon[] Icons;public static ShellRefreshIcon[] Read(object unused){return Icons;}}
'@
$temp=Join-Path ([IO.Path]::GetTempPath()) ('dp-single-shell-refresh-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp|Out-Null
try{
 $script:DpStore=$temp;$script:DpManifest=Join-Path $temp 'pages.xml';$script:DpSuspended=$false;$script:hostReady=$false
 $a=Join-Path $temp 'a.txt';$b=Join-Path $temp 'b.txt';[IO.File]::WriteAllText($a,'a');[IO.File]::WriteAllText($b,'b')
 $script:DpState=[pscustomobject]@{Current=1;Pages=@(1,2);Items=@([pscustomobject]@{Path=$a;Page=1},[pscustomobject]@{Path=$b;Page=2});SystemIconBackup=@()}
 $script:refreshes=0;$script:verified=0;$script:notifications=0
 function Save-DpVerifiedSourceLayout {param($Page)}
 function Set-DpFilePage {param($Page,$Commit,$RegisterNew,$PersistMembership)
  $script:target=$Page
  foreach($entry in $script:DpState.Items){[IO.File]::SetAttributes($entry.Path,$(if($entry.Page -eq $Page){[IO.FileAttributes]::Normal}else{[IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System}))}
 }
 function Set-DpSystemIcons {param($Page)return $false}
 function Notify-DpPageVisibility {param($SystemChanged)$script:notifications++;throw 'Redundant asynchronous Shell batch queued before refresh'}
 function Refresh-DpDesktop {$script:refreshes++;[OriginalDesktopReader]::Icons=@(foreach($entry in $script:DpState.Items){if($entry.Page -eq $script:target){[ShellRefreshIcon]@{Key=$entry.Path}}})}
 function Restore-DpPageLayout {param($Page,[switch]$PassThru,$NavigationClock,$SourcePage)
  $icons=@([OriginalDesktopReader]::Read($null));Assert-DpPageView $Page $icons -VerifyPhysical;$script:verified++
  return [pscustomobject]@{Page=$Page;Verified=$true;Icons=$icons}
 }
 Set-DpFilePage 1;[OriginalDesktopReader]::Icons=@([ShellRefreshIcon]@{Key=$a});Save-DpState
 foreach($page in @(2,1,2,1)){Invoke-DpPageTransaction $page -Animate $false}
 if($script:refreshes -ne 4 -or $script:verified -ne 4 -or $script:notifications -ne 0){throw 'Transition did not retain one verified refresh without an extra notification batch'}
 if($script:DpState.Current -ne 1 -or (Test-Path (Join-Path $temp 'transition.xml'))){throw 'Verified transaction was not committed cleanly'}
 if([IO.File]::ReadAllText($a) -cne 'a' -or [IO.File]::ReadAllText($b) -cne 'b'){throw 'File bytes changed'}
 Write-Host 'PASS: four production transactions, one required refresh per target, zero extra asynchronous notification batches, fresh physical/membership checks, durable commit and unchanged bytes. Controlled Shell adapter, not visual certification.'
}finally{Remove-Item -LiteralPath $temp -Recurse -Force}
