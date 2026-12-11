$ErrorActionPreference='Stop'
Add-Type -Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'Native\DeskPagesFileAttributes.cs')
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'Layouts.ps1')
$temp=Join-Path ([IO.Path]::GetTempPath()) ('dp-batch-check-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $temp|Out-Null
try{
 $a=Join-Path $temp ('a-'+[char]0x0627+'.txt');$b=Join-Path $temp 'b.txt';[IO.File]::WriteAllText($a,'alpha');[IO.File]::WriteAllText($b,'beta');$hashes=@((Get-FileHash $a).Hash,(Get-FileHash $b).Hash)
 $script:DpState=[pscustomobject]@{Items=@([pscustomobject]@{Path=$a;Page=1},[pscustomobject]@{Path=$b;Page=2});SystemIconBackup=@()}
 $plan=New-DpFileVerificationPlan 1;$cases=0
 foreach($af in @(128,6)) {foreach($bf in @(128,6)) {foreach($shown in @(@(),@($a),@($b),@($a,$b))){foreach($physical in @($false,$true)){
  [IO.File]::SetAttributes($a,[IO.FileAttributes]$af);[IO.File]::SetAttributes($b,[IO.FileAttributes]$bf)
  $icons=@(foreach($key in $shown){[pscustomobject]@{Key=$key}});$old='OK';$new='OK'
  try{Assert-DpPageView 1 $icons -VerifyPhysical:$physical}catch{$old=$_.Exception.Message}
  try{Assert-DpPageView 1 $icons -VerifyPhysical:$physical -FilePlan $plan}catch{$new=$_.Exception.Message}
  if(($old -eq 'OK') -ne ($new -eq 'OK')){throw ('Verification parity failed '+$cases+' '+$old+' / '+$new)}
  $cases++
 }}}}
 if((Get-FileHash $a).Hash -ne $hashes[0] -or (Get-FileHash $b).Hash -ne $hashes[1]){throw 'Fixture bytes changed'}
 [IO.File]::SetAttributes($a,[IO.FileAttributes]128);[IO.File]::SetAttributes($b,[IO.FileAttributes]6)
 Assert-DpPageView 1 @([pscustomobject]@{Key=$a}) -FilePlan $plan -VerifyPhysical
 [IO.File]::SetAttributes($a,[IO.FileAttributes]6);$failed=$false
 try{Assert-DpPageView 1 @([pscustomobject]@{Key=$a}) -FilePlan $plan -VerifyPhysical}catch{$failed=$true}
 if(-not $failed){throw 'Plan cached old physical attributes'}
 Remove-Item -LiteralPath $a -Force;Assert-DpPageView 1 @() -FilePlan $plan -VerifyPhysical
 $failed=$false;try{Assert-DpPageView 2 @() -FilePlan $plan}catch{$failed=$true};if(-not $failed){throw 'Plan accepted wrong page'}
 'PASS: 32 paired membership/physical cases, Unicode, changed physical bits, deleted item, wrong-page rejection and unchanged file bytes.'
}finally{Remove-Item -LiteralPath $temp -Recurse -Force}
