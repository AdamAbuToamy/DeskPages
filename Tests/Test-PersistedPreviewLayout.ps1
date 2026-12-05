$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'SnapshotCache.ps1')
Add-Type @'
public static class DeskPagesHost {
 public static bool SnapshotCacheEnabled=true;
 public static string Source,Target;public static int Starts;
 public static void TrackSnapshotItems(string[] rows){}
 public static void SnapshotSceneContext(string context){}
 public static string SnapshotPageStamp(int page){return "STAMP";}
 public static string SavedSnapshotKey(int page){return page==1?Source:Target;}
 public static bool TryBeginCachedPreview(int direction,string source,string target){Starts++;return true;}
}
'@
$root=Join-Path ([IO.Path]::GetTempPath()) ('dp-persisted-layout-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root|Out-Null
try{
 $script:DpLayoutStore=$root;$script:hostReady=$true
 $script:DpState=[PSCustomObject]@{Items=@();SystemIconBackup=@();Workspace=[PSCustomObject]@{PrimaryOnly=$true;SystemPinned=@();SecondaryIcons=@()}}
 $icons=@([PSCustomObject]@{Key='a';Name='Alpha';X=10;Y=20})
 foreach($page in 1,2){[PSCustomObject]@{Page=$page;Icons=$icons}|Export-Clixml (Join-Path $root "page-$page.xml")}
 [DeskPagesHost]::Source=Get-DpSnapshotKey 1 $icons;[DeskPagesHost]::Target=Get-DpSnapshotKey 2 $icons
 # Simulate a new PowerShell process: no resident layout signatures or keys.
 $script:DpLastLayoutSignature=@{};$script:DpSnapshotKeys=@{}
 Initialize-DpSnapshotLayouts
 if(-not(Try-DpCachedPreview 1 2 1)){throw 'Unchanged persisted layouts were not reusable after process startup'}
 [DeskPagesHost]::Target='2:OLD-LAYOUT:STAMP'
 if(Try-DpCachedPreview 1 2 1){throw 'Matching file stamp concealed a different persisted icon layout'}
 $script:DpLastLayoutSignature=@{};Remove-Item -LiteralPath (Join-Path $root 'page-2.xml')
 Initialize-DpSnapshotLayouts
 if(Try-DpCachedPreview 1 2 1){throw 'Missing saved layout was trusted'}
 Write-Host 'PASS: persisted layouts seed fresh-process signatures; unchanged images are reusable; old geometry with matching file stamps and missing layouts are rejected.'
}finally{Remove-Item -LiteralPath $root -Recurse -Force}
