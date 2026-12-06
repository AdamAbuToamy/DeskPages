param([switch]$Child)
$ErrorActionPreference='Stop'
# Use a fresh process: the normal Check command already loaded the real host.
if(-not $Child){
    $exe=[Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    & $exe -NoProfile -File $PSCommandPath -Child
    if($LASTEXITCODE -ne 0){throw 'Animation transaction sequence regression failed.'}
    return
}
$base=Split-Path $PSScriptRoot -Parent
. (Join-Path $base 'StateEngine.ps1')
Add-Type @'
using System;
using System.Collections.Generic;
public static class DeskPagesAnimation {public static bool IsVisible;}
public static class DeskPagesHost {
 public static List<string> Events=new List<string>();
 public static void BeginAnimation(int direction){Events.Add("source-picture");DeskPagesAnimation.IsVisible=true;}
 public static void ConfirmAnimationTarget(int count){Events.Add("confirmed:"+count);}
 public static bool RejectFinish;
 public static void FinishAnimation(){Events.Add("play");if(RejectFinish)throw new InvalidOperationException("Desktop-only capture source required Win32=0");DeskPagesAnimation.IsVisible=false;}
 public static void AbortAnimation(){Events.Add("abort");DeskPagesAnimation.IsVisible=false;}
}
'@
$root=Join-Path ([IO.Path]::GetTempPath()) ('DeskPages-sequence-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
try {
    function Write-DpLog {param($Message)}
    function Save-DpPageLayout {param($Page) [DeskPagesHost]::Events.Add('source-layout');if($script:rejectSource){throw 'Injected source checkpoint failure'}}
    function Set-DpFilePage {param($Page,$Commit,$RegisterNew,[bool]$PersistMembership=$true) if($RegisterNew -eq $false -and $PersistMembership){throw 'Target preparation redundantly persisted unverified membership'};[DeskPagesHost]::Events.Add('visibility:'+ $Page)}
    function Set-DpSystemIcons {param($Page) return $false}
    function Refresh-DpDesktop {}
    function Restore-DpPageLayout {param($Page) [DeskPagesHost]::Events.Add('layout:'+ $Page)
        if($script:case -eq 'VerifiedReady'){return [PSCustomObject]@{Page=$Page;Verified=$true;Icons=@(for($i=0;$i -lt $script:targetCount;$i++){[PSCustomObject]@{Key=('target-'+$i)}})}}
    }
    function Confirm-DpAnimationView {param($Page)
        [DeskPagesHost]::Events.Add('verify-target')
        if($script:rejectTarget){throw 'Target includes a source icon or lacks an expected target icon.'}
        for($i=0;$i -lt $script:targetCount;$i++){[PSCustomObject]@{Key=('target-'+$i)}}
    }
    function Try-DpCachedPreview {param($Source,$Target,$Direction)
        if($script:previewHit){[DeskPagesHost]::Events.Add('cached-preview');[DeskPagesAnimation]::IsVisible=$true;return $true};return $false
    }
    foreach($case in @('Populated','Empty','MixedRejected','CachedReady','VerifiedReady','CachedMiss','CachedRejected','CachedCheckpointRejected','PresentationLost','CachedPresentationLost')){
        $script:DpStore=$root;$script:DpManifest=Join-Path $root 'pages.xml'
        $script:DpSuspended=$false;$script:hostReady=$true
        $script:DpState=[PSCustomObject]@{Current=1;Pages=@(1,2);Items=@()}
        $script:targetCount=3;if($case -eq 'Empty'){$script:targetCount=0}
        $script:rejectSource=$case -eq 'CachedCheckpointRejected';$script:previewHit=$case -in @('CachedReady','VerifiedReady','CachedRejected','CachedCheckpointRejected','CachedPresentationLost');$script:rejectTarget=$case -in @('MixedRejected','CachedRejected')
        [DeskPagesHost]::RejectFinish=$case -in @('PresentationLost','CachedPresentationLost')
        [DeskPagesHost]::Events.Clear();Save-DpState
        $failed=$false;try {Invoke-DpPageTransaction -Page 2} catch {$failed=$true}
        $events=@([DeskPagesHost]::Events)
        if($script:rejectTarget -or $script:rejectSource){
            if(-not $failed -or 'play' -in $events -or $script:DpState.Current -ne 1 -or 'abort' -notin $events){throw 'Invalid target was displayed or committed.'}
        }else{
            $expected=@('source-layout','visibility:1','source-picture','visibility:2','layout:2','verify-target',('confirmed:'+$script:targetCount),'play')
            if($script:previewHit){$expected=@('cached-preview','source-layout','visibility:1','visibility:2','layout:2','verify-target',('confirmed:'+$script:targetCount),'play')}
            if($case -eq 'VerifiedReady'){$expected=@($expected | Where-Object {$_ -ne 'verify-target'})}
            if([DeskPagesHost]::RejectFinish){$expected+=@('abort')}
            if($failed -or ($events -join '|') -ne ($expected -join '|') -or $script:DpState.Current -ne 2){throw ('Wrong sequence: '+($events -join '|'))}
            if([DeskPagesHost]::RejectFinish -and ((Read-DpManifest $script:DpManifest).Current -ne 2 -or (Test-Path (Join-Path $root 'transition.xml')))){throw 'Presentation failure disturbed the committed page.'}
        }
        Write-Host ('PASS: animated transaction '+$case)
    }
    Write-Host 'Simulated host/view adapters; no actual screenshot, Windows paint or physical display verification.'
}finally{Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue}
