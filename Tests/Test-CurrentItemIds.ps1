param([switch]$LiveReadOnly)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
Add-Type -Path @((Join-Path $root 'Native/DeskPagesLayout.cs'),(Join-Path $root 'Native/DeskPagesVisibilitySync.cs'),(Join-Path $root 'Native/OriginalDesktopReader.cs')) -ReferencedAssemblies @('System.Windows.Forms','System.Drawing')
$valid=[Convert]::ToBase64String([byte[]]@(4,0,17,29,0,0))
if([DeskPagesLayout]::ValidateCurrentItemId($valid).Length -ne 6){throw 'Valid current identity was rejected'}
foreach($bytes in @(@(0,0),@(4,0,17),@(1,0,0,0),@(255,255,17,29,0,0),@(4,0,17,29,0,0,7,8))){
 $failed=$false;try{$null=[DeskPagesLayout]::ValidateCurrentItemId([Convert]::ToBase64String([byte[]]$bytes))}catch{$failed=$true}
 if(-not $failed){throw 'Malformed or trailing identity bytes were accepted'}
}
$failed=$false;try{$null=[DeskPagesLayout]::RestoreCurrent($null,@($valid,$valid),@(0,1),@(0,1))}catch{$failed=$_.ToString().Contains('Duplicate current item')}
if(-not $failed){throw 'Duplicate current identities reached COM'}
if([DeskPagesLayout]::RestoreCurrent($null,[string[]]@(),[int[]]@(),[int[]]@()) -ne 0){throw 'Empty batch required a shell view'}
if($LiveReadOnly){
 $shell=New-Object -ComObject Shell.Application;$windows=$shell.Windows();[object]$loc=0;[object]$empty=$null;[int]$hwnd=0
 $desktop=$windows.FindWindowSW([ref]$loc,[ref]$empty,8,[ref]$hwnd,1)
 $icons=@([OriginalDesktopReader]::Read($desktop));foreach($icon in $icons){$null=[DeskPagesLayout]::ValidateCurrentItemId($icon.Id)}
 Write-Host ('PASS: '+$icons.Count+' actual current Desktop identities validated read-only; no positioning call.')
}
Write-Host 'PASS: valid PIDL structure, malformed/truncated/trailing rejection, duplicate batch rejection and empty-batch no-op; no Explorer mutations.'
