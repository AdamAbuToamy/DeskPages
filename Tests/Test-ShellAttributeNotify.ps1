$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
Add-Type -Path (Join-Path $root 'Native/DpOriginalViewRefresh.cs')
$temp=Join-Path ([IO.Path]::GetTempPath()) ('dp-shell-notify-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $temp|Out-Null
try{
 $file=Join-Path $temp ('unicode-'+[char]0x05D0+'.txt');[IO.File]::WriteAllText($file,'unchanged bytes');$hash=(Get-FileHash $file).Hash
 [IO.File]::SetAttributes($file,[IO.FileAttributes]::Hidden)
 if([DpOriginalViewRefresh]::NotifyAttributes(@($file,$file,''),[string[]]@()) -ne 1){throw 'Actual attribute notification was missing or duplicated'}
 if((Get-FileHash $file).Hash -ne $hash -or ([IO.File]::GetAttributes($file) -band 2) -eq 0){throw 'Notification mutated file data or attributes'}
 if([DpOriginalViewRefresh]::NotifyAttributes(@('relative.txt',('C:\'+('x'*300))),@('invalid-guid')) -ne 0){throw 'Unsupported notification input was accepted'}
 Write-Host 'PASS: real Shell Unicode attribute notification, deduplication, unchanged bytes/attributes and unsupported-input fallback. Temporary file only; actual Explorer page readiness remains a separate live check.'
}finally{Remove-Item -LiteralPath $temp -Recurse -Force}
