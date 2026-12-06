$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
Add-Type @'
public class GridSpacing {public int X=95,Y=122;}
public static class DeskPagesLayout {
 public static bool Snap=true;
 public static bool SnapToGrid(object unused){return Snap;}
 public static GridSpacing Spacing(object unused){return new GridSpacing();}
}
'@
foreach($file in @('StateEngine.ps1','Workspace.ps1','Layouts.ps1')){. (Join-Path $root $file)}
$script:DpState=[PSCustomObject]@{Workspace=[PSCustomObject]@{PrimaryOnly=$true}}
function Get-DpMonitorGeometry {return [PSCustomObject]@{Left=0;Top=0;Right=1920;Bottom=1020;Primary=$true}}
function Get-DpDisplaySignal {return 1,1,5000,0}
$script:restores=0
function Restore-DpPageLayout {param($Page)$script:restores++;throw 'Redundant restore loop'}
$temp=Join-Path ([IO.Path]::GetTempPath()) ('dp-native-grid-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp|Out-Null
try{
 $script:DpLayoutStore=$temp;$script:DpMonitorProtection=[PSCustomObject]@{Revision=1;EditRevision=1}
 $saved=@(for($col=0;$col -lt 2;$col++){for($row=0;$row -lt 8;$row++){
  [PSCustomObject]@{Id="$col-$row";Key="$col-$row";Name="$col-$row";X=17+95*$col;Y=2+125*$row}
 }})
 $actual=Copy-DpData $saved;foreach($icon in $actual){$icon.Y=2+122*[int]($icon.Y/125)}
 [PSCustomObject]@{Page=1;Icons=$saved}|Export-Clixml (Join-Path $temp 'page-1.xml')
 $hash=(Get-FileHash (Join-Path $temp 'page-1.xml')).Hash
 $effective=@(Get-DpGridLayoutIcons $saved $actual)
 for($i=0;$i -lt $actual.Count;$i++){if($effective[$i].X -ne $actual[$i].X -or $effective[$i].Y -ne $actual[$i].Y){throw 'Saved 125-pixel grid was not projected onto the actual 122-pixel native grid'}}
 foreach($i in 1..100){$null=Protect-DpMonitorArrangement 1 $actual}
 if($script:restores -ne 0 -or (Get-FileHash (Join-Path $temp 'page-1.xml')).Hash -ne $hash){throw 'Stable native grid triggered repair or changed saved bytes'}
 [DeskPagesLayout]::Snap=$false;$free=@(Get-DpGridLayoutIcons $saved $actual)
 for($i=0;$i -lt $saved.Count;$i++){if($free[$i].X -ne $saved[$i].X -or $free[$i].Y -ne $saved[$i].Y){throw 'Free-form positions changed with native grid disabled'}}
 [DeskPagesLayout]::Snap=$true
 $colliding=@([PSCustomObject]@{Key='x';X=17;Y=2},[PSCustomObject]@{Key='y';X=18;Y=3})
 $fit=@(Get-DpGridLayoutIcons $colliding $actual)
 if(@($fit|ForEach-Object {"$($_.X),$($_.Y)"}|Select-Object -Unique).Count -ne 2){throw 'Grid normalization introduced duplicate slots'}
 if($saved[7].Y -ne 877){throw 'Saved source objects were mutated'}
 Write-Host 'PASS: native spacing 125->122 remains stable across 100 protection checks, zero restores/writes, grid-disabled free-form preservation, collision avoidance and unmodified original data.'
}finally{Remove-Item -LiteralPath $temp -Recurse -Force}
