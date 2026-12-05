$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'StateEngine.ps1')
$item=[PSCustomObject]@{Page=1;Pinned=$false}
if(-not(Test-DpFileVisible $item 1) -or (Test-DpFileVisible $item 2)){throw 'Fallback membership changed'}
$item.Pinned=$true
if(-not(Test-DpFileVisible $item 2)){throw 'Fallback pinning changed'}
function Test-DpItemVisible {param($Entry,$Page)return $false}
if(Test-DpFileVisible $item 1){throw 'Workspace policy was bypassed'}
function Test-DpItemVisible {param($Entry,$Page)return $Page -eq 2}
if((Test-DpFileVisible $item 1) -or -not(Test-DpFileVisible $item 2)){throw 'Policy replacement used a stale binding'}
Write-Host 'PASS: membership/pinning fallback, optional workspace policy, and dynamic replacement retain visibility semantics without per-item Get-Command dispatch.'
