$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. (Join-Path $root 'SnapshotCache.ps1')
Add-Type @'
using System;
using System.Collections.Generic;
public static class DeskPagesHost {
 public static bool SnapshotCacheEnabled=true;
 public static List<string> Events=new List<string>();
 public static void TrackSnapshotItems(string[] rows){if(rows.Length!=1)throw new Exception("Startup rows missing");Events.Add("rows");}
 public static void SnapshotSceneContext(string context){if(context.Length==0)throw new Exception("Startup context missing");Events.Add("scope");}
 public static void UpdatePages(int[] pages,int current){Events.Add("pages");}
 public static void ShowError(string text){throw new Exception(text);}
}
'@
$script:DpState=[PSCustomObject]@{Current=1;Items=@([PSCustomObject]@{Path='fixture';Page=1;Pinned=$false;Secondary=$false});SystemIconBackup=@();Workspace=[PSCustomObject]@{PrimaryOnly=$true;SystemPinned=@();SecondaryIcons=@()}}
$script:DpSuspended=$false
function Get-DpActivePages {return 1,2}
function Write-DpLog {param($Message)throw $Message}
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'Agent.ps1'),[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Agent parser failed'}
$function=$ast.Find({param($node)$node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Invoke-DpAction'},$true)
& $function.Body.GetScriptBlock() 9004
if(([DeskPagesHost]::Events -join ',') -ne 'rows,scope,pages'){throw ('First agent dispatch primed pages before initializing the snapshot scene: '+([DeskPagesHost]::Events -join ','))}
Write-Host 'PASS: production startup action initializes tracked rows and scene before page priming; no desktop/profile or live host constructed.'
