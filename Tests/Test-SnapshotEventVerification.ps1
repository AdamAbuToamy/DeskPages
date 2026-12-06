$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. (Join-Path $root 'SnapshotCache.ps1')
Add-Type -Path (Join-Path $root 'Native/DeskPagesSnapshotInvalidation.cs')
Add-Type @'
public static class DeskPagesHost {
 public static bool SnapshotCacheEnabled=true,SnapshotRefreshRequired;
 public static int Captures;public static bool Changed;
 public static bool NeedsSnapshotCapture(string key){return Changed;}
 public static void SnapshotSceneContext(string context){}
 public static void TrackSnapshotItems(string[] rows){}
 public static void WarmSnapshot(string key){Captures++;}
}
'@
$temp=Join-Path ([IO.Path]::GetTempPath()) ('dp-event-verify-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp | Out-Null
try{
 $script:DpStore=$temp;$script:DpSuspended=$false
 $script:DpState=[PSCustomObject]@{Current=1;Items=@();SystemIconBackup=@()}
 function Save-DpVerifiedSourceLayout {param($Page)}
 function Get-DpSnapshotKey {param($Page)return '1:verified-layout:verified-files'}
 foreach($evt in @(0x8000,0x8001,0x8004,0x800b,0x800c,0x8015)){
  foreach($i in 1..200){
   [DeskPagesHost]::SnapshotRefreshRequired=[DeskPagesSnapshotInvalidation]::RequiresPixelRefresh($evt)
   Warm-DpCurrentSnapshot
  }
 }
 if([DeskPagesHost]::Captures -ne 0){throw 'Unchanged Explorer rebuild/layout/name notifications forced recapture'}
 [DeskPagesHost]::Changed=$true;Warm-DpCurrentSnapshot
 if([DeskPagesHost]::Captures -ne 1){throw 'Changed verified layout/content was ignored'}
 [DeskPagesHost]::Changed=$false
 [DeskPagesHost]::SnapshotRefreshRequired=[DeskPagesSnapshotInvalidation]::RequiresPixelRefresh(0x8019)
 Warm-DpCurrentSnapshot
 if([DeskPagesHost]::Captures -ne 2){throw 'Pixel-only content update was ignored'}
 Write-Host 'PASS: 1,200 unchanged shell/scroll notifications cause zero captures; changed keys and pixel-only content still capture. Adapter fixture; no user desktop changes.'
}finally{Remove-Item -LiteralPath $temp -Recurse -Force}
