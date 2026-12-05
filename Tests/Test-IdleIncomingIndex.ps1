$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot -Parent
. (Join-Path $base 'StateEngine.ps1');. (Join-Path $base 'Visibility.ps1')
$root=Join-Path ([IO.Path]::GetTempPath()) ('dp-idle-index-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
try{
 function Get-ItemProperty {param($Path,$Name,$ErrorAction) [PSCustomObject]@{ShowSuperHidden=0}}
 function Save-DpVerifiedSourceLayout {param($Page)}
 function Refresh-DpDesktop {$script:refreshes++}
 function Restore-DpPageLayout {param($Page)}
 function Get-DpIncomingPage {if([int]$script:DpState.Workspace.Inbox -gt 0){return [int]$script:DpState.Workspace.Inbox};return [int]$script:DpState.Current}
 foreach($inbox in @(0,1,2)){
  $case=Join-Path $root ('inbox-'+$inbox);$script:DpDesktop=Join-Path $case 'Desktop';$script:DpPublic=Join-Path $case 'Public';$script:DpStore=Join-Path $case 'Store';$script:DpManifest=Join-Path $script:DpStore 'pages.xml'
  New-Item -ItemType Directory -Force $script:DpDesktop,$script:DpPublic,$script:DpStore | Out-Null
  $script:DpState=[PSCustomObject]@{Current=1;Pages=@(1,2);Items=@();Workspace=[PSCustomObject]@{Inbox=$inbox}}
  $script:DpSuspended=$false;$script:DpEdgeDrag=$null;$script:DpNewItemContext=$null;$script:refreshes=0
  $file=Join-Path $script:DpPublic 'new-item.txt';[IO.File]::WriteAllText($file,'preserve exact contents');$hash=(Get-FileHash $file).Hash
  if(-not(Sync-DpIncomingPageFiles 1)){throw 'New item was left unindexed until navigation'}
  $saved=Read-DpManifest $script:DpManifest;$expected=if($inbox -eq 2){2}else{1}
  if(@($saved.Items).Count -ne 1 -or [int]$saved.Items[0].Page -ne $expected){throw 'Idle registration lost membership or inbox destination'}
  if($script:refreshes -ne $(if($inbox -eq 2){1}else{0})){throw 'Unnecessary Explorer refresh or missing inbox refresh'}
  if((Get-FileHash $file).Hash -ne $hash){throw 'Idle registration changed file contents'}
  $stamp=(Get-FileHash $script:DpManifest).Hash
  if((Sync-DpIncomingPageFiles 1) -or (Get-FileHash $script:DpManifest).Hash -ne $stamp){throw 'Unchanged index was persisted again'}
  $script:DpEdgeDrag=[PSCustomObject]@{Source=1};$second=Join-Path $script:DpDesktop 'during-drag.txt';[IO.File]::WriteAllText($second,'defer')
  if((Sync-DpIncomingPageFiles 1) -or @($script:DpState.Items).Count -ne 1){throw 'Idle registration touched an active drag'}
  Write-Host ('PASS: idle registration inbox='+$inbox+'; durable membership, unchanged contents, no redundant refresh/write, active drag fenced. Temporary folders, mocked Explorer refresh.')
 }
}finally{Remove-Item -LiteralPath $root -Recurse -Force}
