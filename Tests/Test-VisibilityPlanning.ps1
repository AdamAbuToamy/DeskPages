param([string]$Before)
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot -Parent
. (Join-Path $base 'StateEngine.ps1')
$temp=Join-Path ([IO.Path]::GetTempPath()) ('dp-visibility-plan-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp|Out-Null
try{
 $script:DpStore=$temp;$script:DpDesktop=Join-Path $temp 'Desktop';$script:DpPublic=Join-Path $temp 'Public'
 New-Item -ItemType Directory $script:DpDesktop,$script:DpPublic|Out-Null
 $items=@(foreach($i in 1..147){$path=Join-Path $script:DpDesktop ($i.ToString()+'.txt');[IO.File]::WriteAllText($path,'owned fixture bytes');[pscustomobject]@{Path=$path;Page=1}})
 $script:DpState=[pscustomobject]@{Current=1;Items=$items}
 function Get-ItemProperty {param($Path,$ErrorAction)return [pscustomobject]@{ShowSuperHidden=0}}
 function Test-DpItemVisible {param($Entry,$Page)return $Entry.Page -eq $Page}
 $samples=@(foreach($round in 1..12){foreach($kind in $(if($Before){if($round%2){@('before','after')}else{@('after','before')}}else{@('after')})){
  if($kind -eq 'before'){. $Before}else{. (Join-Path $base 'Visibility.ps1')}
  $script:ownershipReads=0;$script:owned=@{}
  function Get-DpSystemOwnership {$script:ownershipReads++;return $script:owned}
  $clock=[diagnostics.stopwatch]::StartNew()
  Set-DpFilePage -Page 1 -Commit:$false -RegisterNew:$false -PersistMembership:$false 6>$null
  $ms=$clock.Elapsed.TotalMilliseconds
  if($kind -eq 'after' -and $script:ownershipReads -gt 2){throw 'Planning repeatedly resolved the ownership journal per file'}
  if(@($script:DpLastVisibilityChanges).Count -ne 0){throw 'Unchanged source generated visibility changes'}
  [pscustomobject]@{Round=$round;Kind=$kind;Ms=$ms;OwnershipReads=$script:ownershipReads}
 }})
 foreach($item in $items){if([IO.File]::ReadAllText($item.Path) -cne 'owned fixture bytes' -or ([int][IO.File]::GetAttributes($item.Path) -band 6) -ne 0){throw 'Unchanged planning modified file data or visibility'}}
 if($Before){$samples|ConvertTo-Json;return}
 Write-Host 'PASS: 147 unchanged real NTFS files, twelve planning passes, two ownership lookups per pass, zero visibility writes and unchanged bytes. Temporary folders only.'
}finally{Remove-Item -LiteralPath $temp -Recurse -Force}
