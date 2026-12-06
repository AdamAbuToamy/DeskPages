$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'Layouts.ps1')
Add-Type @'
using System;
public class LayoutPoint {public string Id,Key,Name;public int X,Y;}
public static class OriginalDesktopReader {public static LayoutPoint[] Icons;public static LayoutPoint[] Read(object unused){return Icons;}}
public static class DeskPagesLayout {
 public static int Calls,Count,FastCalls;public static bool Reject;
 public static int RestoreCurrent(object unused,string[] ids,int[] xs,int[] ys){FastCalls++;return Restore(unused,ids,xs,ys);}
 public static int Restore(object unused,string[] ids,int[] xs,int[] ys){
  Calls++;Count=ids.Length;if(!Reject)for(int i=0;i<ids.Length;i++)foreach(var icon in OriginalDesktopReader.Icons)if(icon.Id==ids[i]){icon.X=xs[i];icon.Y=ys[i];}return ids.Length;
 }
}
'@
$root=Join-Path ([IO.Path]::GetTempPath()) ('dp-layout-noop-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root|Out-Null
try{
 $script:DpLayoutStore=$root;$script:DpState=[PSCustomObject]@{Items=@();SystemIconBackup=@()}
 $a=[LayoutPoint]@{Id='a';Key='a';Name='a';X=10;Y=20};$b=[LayoutPoint]@{Id='b';Key='b';Name='b';X=100;Y=20}
 [OriginalDesktopReader]::Icons=@($a,$b)
 [PSCustomObject]@{Page=1;Icons=@($a,$b)}|Export-Clixml (Join-Path $root 'page-1.xml')
 Restore-DpPageLayout 1
 if([DeskPagesLayout]::Calls -ne 0){throw 'Already positioned icons were needlessly moved/repainted'}
 $view=Restore-DpPageLayout 1 -PassThru
 if(-not $view.Verified -or $view.Page -ne 1 -or @($view.Icons).Count -ne 2){throw 'Settled and positioned view was not published for the renderer'}
 $failed=$false;try{$null=Restore-DpPageLayout 1 -AllowMixed $true -PassThru}catch{$failed=$_.ToString().Contains('mixed view')}
 if(-not $failed){throw 'Mixed view was published for rendering'}
 $a.X=50;Restore-DpPageLayout 1
 if([DeskPagesLayout]::Calls -ne 1 -or [DeskPagesLayout]::FastCalls -ne 1 -or [DeskPagesLayout]::Count -ne 1 -or $a.X -ne 10){throw 'Only the moved icon should be restored through the current-identity batch'}
 [DeskPagesLayout]::Reject=$true;$a.X=50;$failed=$false
 try{Restore-DpPageLayout 1}catch{$failed=$_.ToString().Contains('Windows did not retain')}
 if(-not $failed){throw 'Rejected placement bypassed position verification'}
 Write-Host 'PASS: no COM positioning for already correct icons, only changed positions restored, rejected placement still blocked. Controlled Explorer adapter.'
}finally{Remove-Item -LiteralPath $root -Recurse -Force}
