$ErrorActionPreference='Stop'
Add-Type -Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'Native\DeskPagesFileAttributes.cs')
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'Layouts.ps1')
Add-Type @"
using System.IO;
public class BatchIcon {public string Id,Key,Name;public int X,Y;}
public static class OriginalDesktopReader {
 public static BatchIcon[] Icons;public static int Reads;public static string ChangePath;
 public static BatchIcon[] Read(object unused){Reads++;if(Reads==3 && ChangePath!=null)File.SetAttributes(ChangePath,FileAttributes.Hidden|FileAttributes.System);return Icons;}
}
public static class DeskPagesLayout {public static int RestoreCurrent(object unused,string[] ids,int[] xs,int[] ys){return 0;}}
"@
$temp=Join-Path ([IO.Path]::GetTempPath()) ('dp-batch-restore-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $temp|Out-Null
try{
 $file=Join-Path $temp 'safe.txt';[IO.File]::WriteAllText($file,'unchanged fixture bytes');$hash=(Get-FileHash $file).Hash
 $script:DpLayoutStore=$temp;$script:DpState=[pscustomobject]@{Items=@([pscustomobject]@{Path=$file;Page=1});SystemIconBackup=@()}
 $icon=[BatchIcon]@{Id='test-id';Key=$file;Name='safe';X=10;Y=20};[OriginalDesktopReader]::Icons=@($icon)
 [pscustomobject]@{Page=1;Icons=@($icon)}|Export-Clixml (Join-Path $temp 'page-1.xml')
 $view=Restore-DpPageLayout 1 -PassThru
 if(-not $view.Verified -or [OriginalDesktopReader]::Reads -lt 3){throw 'Batch restore lost stable or final live reads'}
 [OriginalDesktopReader]::Reads=0;[OriginalDesktopReader]::ChangePath=$file;$failed=$false
 try{$null=Restore-DpPageLayout 1 -PassThru}catch{$failed=$_.ToString().Contains('Physical file visibility')}
 if(-not $failed){throw 'Final fresh check accepted attributes changed after planning'}
 if((Get-FileHash $file).Hash -ne $hash){throw 'Fixture bytes changed'}
 'PASS: actual Restore-DpPageLayout uses batched poll plan, keeps stable live reads and rejects physical attribute changes after plan creation at final verification. Temporary files only.'
}finally{Remove-Item -LiteralPath $temp -Recurse -Force}