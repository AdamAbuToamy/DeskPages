$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot -Parent
. (Join-Path $base 'StateEngine.ps1');. (Join-Path $base 'Layouts.ps1')
Add-Type @'
public class CheckpointIcon {public string Id="a",Key="a",Name="a";public int X=10,Y=20;}
public static class OriginalDesktopReader {public static CheckpointIcon Icon=new CheckpointIcon();public static object[] Read(object unused){return new object[]{Icon};}}
public static class DeskPagesLayout {public static bool IsLabelEditing(){return false;}}
public static class DeskPagesHost {public static bool CreationInputBusy=false;public static int Saved;public static void CheckpointSaved(){Saved++;}public static void UpdatePages(int[] pages,int current){}public static void ShowError(string text){throw new System.Exception(text);}}
'@
$temp=Join-Path ([IO.Path]::GetTempPath()) ('dp-lazy-checkpoint-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $temp|Out-Null
try{
 $script:DpStore=$temp;$script:DpLayoutStore=$temp;$script:DpSuspended=$false;$script:hostReady=$false
 $script:DpState=[PSCustomObject]@{Current=1;Items=@();SystemIconBackup=@();Workspace=[PSCustomObject]@{PrimaryOnly=$false}}
 function Connect-DpDesktop {}
 function Get-DpActivePages {return 1,2}
 function Sync-DpMonitorProfile {}
 function Sync-DpIncomingPageFiles {param($Page)return $false}
 function Write-DpLog {param($Message)throw $Message}
 $script:captures=0;$script:history=0
 function Get-DpWorkspaceSnapshot {$script:captures++;return [PSCustomObject]@{OldX=(Import-Clixml (Join-Path $temp 'page-1.xml')).Icons[0].X}}
 function Save-DpAppliedWorkspaceOperation {param($Before,$Operation)if($Before.OldX -ne 10 -or (Import-Clixml (Join-Path $temp 'page-1.xml')).Icons[0].X -ne 40){throw 'Undo checkpoint did not bracket the layout write'};$script:history++}
 Save-DpPageLayout 1
 $tokens=$null;$errors=$null;$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $base 'Agent.ps1'),[ref]$tokens,[ref]$errors)
 $action=$ast.Find({param($n)$n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-DpAction'},$true).Body.GetScriptBlock()
 foreach($n in 1..10){& $action 9100}
 if($script:captures -ne 0 -or $script:history -ne 0){throw 'Unchanged autosave enumerated file identities or built a full undo snapshot'}
 [OriginalDesktopReader]::Icon.X=40;& $action 9100
 if($script:captures -ne 1 -or $script:history -ne 1 -or [DeskPagesHost]::Saved -ne 11){throw 'Changed layout lost its undo/checkpoint record'}
 Write-Host 'PASS: 10 unchanged real checkpoint actions create zero workspace snapshots; changed layout captures the old state before writing and records undo afterward. Temporary files only.'
}finally{Remove-Item -LiteralPath $temp -Recurse -Force}
