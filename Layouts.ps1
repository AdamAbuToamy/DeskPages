function New-DpFileVerificationPlan {
    param([int]$Page)
    if(-not ('DeskPagesFileAttributes' -as [type]) -or -not [DeskPagesFileAttributes].GetMethod('VerifyMembership')){return $null}
    $paths=[Collections.Generic.List[string]]::new();$expected=[Collections.Generic.List[bool]]::new()
    $policy=$ExecutionContext.SessionState.InvokeCommand.GetCommand('Test-DpItemVisible',[Management.Automation.CommandTypes]::All)
    foreach($entry in $script:DpState.Items){
        $paths.Add([string]$entry.Path)
        $shown=if($policy){& $policy $entry $Page}else{[int]$entry.Page -eq $Page -or ($entry.PSObject.Properties['Pinned'] -and [bool]$entry.Pinned)}
        $expected.Add([bool]$shown)
    }
    return [PSCustomObject]@{Page=$Page;Paths=$paths.ToArray();Expected=$expected.ToArray()}
}
function Save-DpPageLayout {
    param([int]$Page,[scriptblock]$BeforeWrite)
    if ($script:DpSuspended) {return}
    if($script:DpMonitorProtection -and (Get-DpDisplaySignal)[3] -eq 1){return}
    if (Test-Path -LiteralPath (Join-Path $script:DpStore 'transition.xml')) {throw 'Cannot save a layout during an incomplete transition.'}
    if($script:DpState.PSObject.Properties['Workspace'] -and $Page -in @($script:DpState.Workspace.Locked) -and (Test-Path -LiteralPath (Join-Path $script:DpLayoutStore "page-$Page.xml"))){Restore-DpPageLayout $Page}
    if((Get-Command Sync-DpMonitorProfile -ErrorAction SilentlyContinue) -and -not $script:DpMonitorSyncBusy){Sync-DpMonitorProfile}
    $displaySignal=$null
    if(Get-Command Get-DpDisplaySignal -ErrorAction SilentlyContinue){$displaySignal=Get-DpDisplaySignal}
    Connect-DpDesktop
    $icons = @([OriginalDesktopReader]::Read($script:originalDesktop))
    Assert-DpPageView -Page $Page -Icons $icons
    if(Get-Command Protect-DpMonitorArrangement -ErrorAction SilentlyContinue){$icons=@(Protect-DpMonitorArrangement -Page $Page -Icons $icons)}
    if(Get-Command Repair-DpPrimaryPlacement -ErrorAction SilentlyContinue){$icons=@(Repair-DpPrimaryPlacement -Page $Page -Icons $icons)}
    if((Get-Command Sync-DpSecondaryIcons -ErrorAction SilentlyContinue) -and -not(Test-Path -LiteralPath (Join-Path $script:DpStore 'transition.xml'))){Sync-DpSecondaryIcons $icons}
    if (-not $script:DpLastLayoutSignature) {$script:DpLastLayoutSignature=@{}}
    $signature=($icons | Sort-Object -Property @('Key','Name') | ForEach-Object {"$($_.Key)|$($_.Name)|$($_.X)|$($_.Y)"}) -join "`n"
    $path = Join-Path $script:DpLayoutStore "page-$Page.xml"
    if ($script:DpLastLayoutSignature.ContainsKey($Page) -and
        $script:DpLastLayoutSignature[$Page] -eq $signature -and
        (Test-Path -LiteralPath $path)) {return}
    if($script:DpState.PSObject.Properties['Workspace'] -and $script:DpState.Workspace.MonitorKey -and -not $script:DpMonitorSyncBusy){
        if((Get-DpMonitorKey) -ne $script:DpState.Workspace.MonitorKey){throw 'Display geometry changed; layout saving is blocked.'}
    }
    $snapshot = [PSCustomObject]@{Page=$Page; SavedAt=[DateTime]::UtcNow; Icons=$icons}
    if($null -ne $displaySignal -and (Get-DpDisplaySignal)[0] -ne $displaySignal[0]){throw 'Display changed during layout capture; layout saving is blocked.'}
    if($BeforeWrite){& $BeforeWrite}
    $history=Join-Path $script:DpLayoutStore 'History'
    New-Item -ItemType Directory -Path $history -Force | Out-Null
    if (Test-Path -LiteralPath $path) {
        Copy-Item -LiteralPath $path -Destination (Join-Path $history ("page-$Page-"+[DateTime]::UtcNow.Ticks+'.xml'))
    }
    Write-DpAtomicXml -Path $path -Value $snapshot
    $script:DpLastLayoutSignature[$Page]=$signature
}

function Protect-DpMonitorArrangement {param([int]$Page,[object[]]$Icons)
    if($null -eq $script:DpMonitorProtection){return $Icons}
    $signal=Get-DpDisplaySignal
    if($signal[0] -ne $script:DpMonitorProtection.Revision){throw 'Display changed during layout capture; layout saving is blocked.'}
    if($signal[1] -ne $script:DpMonitorProtection.EditRevision -and $signal[2] -ge 1000){
        $script:DpMonitorProtection=$null;Set-DpMonitorWatch $false;return $Icons
    }
    $path=Join-Path $script:DpLayoutStore "page-$Page.xml"
    if(-not(Test-Path -LiteralPath $path)){return $Icons}
    $saved=@((Import-Clixml -LiteralPath $path).Icons)
    if(Get-Command Get-DpScopedLayoutIcons -ErrorAction SilentlyContinue){$saved=@(Get-DpScopedLayoutIcons -Saved $saved -Current $Icons)}
    $targets=@(Resolve-DpLayoutTargets -Saved $saved -Current $Icons)
    $byId=@{};foreach($icon in $Icons){$byId[$icon.Id]=$icon}
    foreach($target in $targets){
        $icon=$byId[$target.Id]
        if([Math]::Abs($icon.X-$target.X) -gt 2 -or [Math]::Abs($icon.Y-$target.Y) -gt 2){
            Restore-DpPageLayout $Page
            $actual=@([OriginalDesktopReader]::Read($script:originalDesktop));Assert-DpPageView -Page $Page -Icons $actual
            return $actual
        }
    }
    return $Icons
}

function Resolve-DpLayoutTargets {
    param([object[]]$Saved, [object[]]$Current)
    $saved=@($Saved); $now=@($Current)
    $byKey = @{}; $byName = @{}
    foreach ($icon in $saved) {
        if ($icon.PSObject.Properties['Key'] -and $icon.Key) {$byKey[$icon.Key] = $icon}
    }
    foreach ($group in ($saved | Group-Object Name)) {
        if ($group.Count -eq 1) {$byName[$group.Name] = $group.Group[0]}
    }
    $duplicates = @{}
    foreach ($group in ($now | Group-Object Name)) {$duplicates[$group.Name]=$group.Count}
    foreach ($icon in $now) {
            $old = $null
            if ($icon.Key) {$old=$byKey[$icon.Key]}
            if ($null -eq $old -and $duplicates[$icon.Name] -eq 1) {$old=$byName[$icon.Name]}
            if ($null -ne $old) {
                [PSCustomObject]@{Id=$icon.Id; X=[int]$old.X; Y=[int]$old.Y}
            }
    }
}

function Restore-DpPageLayout {
    param([int]$Page,[bool]$AllowMixed=$false,[switch]$PassThru,[Diagnostics.Stopwatch]$NavigationClock,[int]$SourcePage=0)
    $path = Join-Path $script:DpLayoutStore "page-$Page.xml"
    $saved=@()
    if (Test-Path -LiteralPath $path) {
        try {$saved=@((Import-Clixml -LiteralPath $path).Icons | Where-Object {$null -ne $_})}
        catch {
            if (-not (Test-Path -LiteralPath ($path+'.previous'))) {throw}
            $saved=@((Import-Clixml -LiteralPath ($path+'.previous')).Icons | Where-Object {$null -ne $_})
        }
    }

    # Require a stable complete page, rather than two equally empty startup samples.
    $lastSignature=$null; $lastValid=$false; $now=@();$ready=$false
    $filePlan=if($AllowMixed){$null}else{New-DpFileVerificationPlan $Page}
    $settle=[Diagnostics.Stopwatch]::StartNew()
    while($settle.ElapsedMilliseconds -lt 5000) {
        $now=@([OriginalDesktopReader]::Read($script:originalDesktop))
        $signature=($now | Sort-Object Key | ForEach-Object {"$($_.Key)|$($_.X)|$($_.Y)"}) -join "`n"
        # Identical consecutive views need no third full file-policy scan.
        # PassThru still performs a fresh physical/membership check after
        # positioning, immediately before publishing the target.
        if ($lastValid -and $signature -eq $lastSignature) {$ready=$true;break}
        try {if(-not $AllowMixed){Assert-DpPageView -Page $Page -Icons $now -FilePlan $filePlan};$lastValid=$true} catch {$lastValid=$false}
        $lastSignature=$signature
        Start-Sleep -Milliseconds 20
    }
    if (-not $ready) {throw 'Explorer did not finish displaying the expected page. Saved layouts were preserved.'}
    if($NavigationClock){Write-DpNavigationPhase 'layout-membership-ready' $NavigationClock $SourcePage $Page}
    if(Get-Command Get-DpScopedLayoutIcons -ErrorAction SilentlyContinue){$saved=@(Get-DpScopedLayoutIcons -Saved $saved -Current $now)}
    $targets = @(Resolve-DpLayoutTargets -Saved $saved -Current $now)
    $byId=@{};foreach($icon in $now){$byId[$icon.Id]=$icon}
    $moved=@($targets | Where-Object {
        $icon=$byId[$_.Id]
        $null -eq $icon -or [Math]::Abs($icon.X-$_.X) -gt 2 -or [Math]::Abs($icon.Y-$_.Y) -gt 2
    })
    if($script:hostReady){try{[DeskPagesStartupGate]::Log('layout placement: targets='+$targets.Count+'; moved='+$moved.Count)}catch{}}
    if($NavigationClock){Write-DpNavigationPhase 'layout-geometry-ready' $NavigationClock $SourcePage $Page}
    if ($moved.Count) {
        $ids=[string[]]@($moved | ForEach-Object {$_.Id});$xs=[int[]]@($moved | ForEach-Object {$_.X});$ys=[int[]]@($moved | ForEach-Object {$_.Y})
        if([DeskPagesLayout].GetMethod('RestoreCurrent')){$null=[DeskPagesLayout]::RestoreCurrent($script:originalDesktop,$ids,$xs,$ys)}
        else{$null=[DeskPagesLayout]::Restore($script:originalDesktop,$ids,$xs,$ys)}
    }
    if($NavigationClock){Write-DpNavigationPhase 'layout-position-submit' $NavigationClock $SourcePage $Page}
    if ($targets.Count) {
        $positions=[Diagnostics.Stopwatch]::StartNew();$positioned=$false
        $lastPositionSignature=$signature
        while($positions.ElapsedMilliseconds -lt 1200){
            $actual=@([OriginalDesktopReader]::Read($script:originalDesktop))
            $byId=@{};foreach($icon in $actual){$byId[$icon.Id]=$icon}
            $positioned=$true
            foreach($target in $targets) {
                $icon=$byId[$target.Id]
                if ($null -eq $icon -or [Math]::Abs($icon.X-$target.X) -gt 2 -or [Math]::Abs($icon.Y-$target.Y) -gt 2) {$positioned=$false;break}
            }
            if($positioned){
                if(-not $PassThru){break}
                $positionSignature=($actual | Sort-Object Key | ForEach-Object {"$($_.Key)|$($_.X)|$($_.Y)"}) -join "`n"
                if($positionSignature -eq $lastPositionSignature){break}
                $lastPositionSignature=$positionSignature;$positioned=$false
            }else{$lastPositionSignature=$null}
            Start-Sleep -Milliseconds 20
        }
        if(-not $positioned){throw 'Windows did not retain the requested icon positions. Turn off Auto arrange icons; no saved layout was overwritten.'}
    }
    if($PassThru){
        if($AllowMixed){throw 'A mixed view cannot be published as a verified page.'}
        $verified=@(if($targets.Count){$actual}else{$now})
        Assert-DpPageView -Page $Page -Icons $verified -VerifyPhysical
        if($NavigationClock){Write-DpNavigationPhase 'layout-view-verified' $NavigationClock $SourcePage $Page}
        return [PSCustomObject]@{Page=$Page;Verified=$true;Icons=$verified}
    }
    elseif(-not $AllowMixed){Assert-DpPageView -Page $Page -Icons $(if($targets.Count){$actual}else{$now})}
}

function Set-DeskPage {
    param([ValidateRange(1,99)][int]$Page,[bool]$Animate=$true,[ValidateRange(-1,1)][int]$Direction=0)
    $feedback=$script:hostReady -and [int]$script:DpState.Current -ne $Page
    if($feedback){[DeskPagesHost]::BeginPageFeedback($Page,$Direction)}
    try {
        if(Get-Command Sync-DpMonitorProfile -ErrorAction SilentlyContinue){Sync-DpMonitorProfile}
        Invoke-DpPageTransaction -Page $Page -Animate $Animate -Direction $Direction
        if($feedback){[DeskPagesHost]::CompletePageFeedback()}
    } catch {
        if($feedback){[DeskPagesHost]::FailPageFeedback()}
        throw
    }
}

function Recover-DpDesktop {
    if(-not $script:DpSuspended -and -not (Test-Path -LiteralPath (Join-Path $script:DpStore 'transition.xml'))){
        try{Save-DpPageLayout ([int]$script:DpState.Current)}catch{Write-DpLog 'Show-all kept existing snapshots because the current view could not be verified.'}
    }
    Suspend-DpSession
    Connect-DpDesktop
    $errors=[Collections.Generic.List[string]]::new()
    foreach ($entry in $script:DpState.Items) {
        try {Set-DpHidden -Path $entry.Path -Hidden $false}
        catch {$errors.Add([string]$_)}
    }
    Set-DpSystemIcons 1 -Original
    Refresh-DpDesktop
    # Show-all is a suspended view, never page 1 membership.
    # Preserve every saved page layout and leave manifest.Current intact.
    if ($errors.Count) {throw ($errors -join "`n")}
    Restore-DpMergedDesktop
    Remove-Item -LiteralPath (Join-Path $script:DpStore 'transition.xml') -ErrorAction SilentlyContinue
}

function Read-DpVisibleIcons { [OriginalDesktopReader]::Read($script:originalDesktop) }
function Assert-DpPhysicalPage {
    param([int]$Page)
    $nativeAttributes='DeskPagesFileAttributes' -as [type]
    $visibilityPolicy=$ExecutionContext.SessionState.InvokeCommand.GetCommand('Test-DpItemVisible',[Management.Automation.CommandTypes]::All)
    foreach($entry in $script:DpState.Items){
        if($nativeAttributes){$attrs=[DeskPagesFileAttributes]::Read($entry.Path);if($attrs -lt 0){continue}}
        else{
            try {$attrs=[int][IO.File]::GetAttributes($entry.Path)}
            catch [IO.FileNotFoundException] {continue}
            catch [IO.DirectoryNotFoundException] {continue}
        }
        if(($attrs -band 1024) -ne 0){continue}
        $hidden=($attrs -band 2) -ne 0
        $expected=if($visibilityPolicy){& $visibilityPolicy $entry $Page}else{[int]$entry.Page -eq $Page -or ($entry.PSObject.Properties['Pinned'] -and [bool]$entry.Pinned)}
        $shouldHide=-not $expected
        if($hidden -ne $shouldHide -or ($shouldHide -and ($attrs -band 6) -ne 6)){
            throw 'Physical file visibility does not match the target page; transition blocked.'
        }
    }
}
function Update-DpTargetView {
    param([int]$Page)
    # Attribute/namespace notifications may already have completed. Refreshing
    # a verified view again rebuilds clean icons and restarts asynchronous work.
    try{
        $icons=@([OriginalDesktopReader]::Read($script:originalDesktop))
        Assert-DpPageView -Page $Page -Icons $icons -VerifyPhysical
        return $true
    }catch{
        # A stale, partial or unavailable view keeps the original refresh path.
        # Restore/settling and final verification still run before committing.
    }
    Refresh-DpDesktop
    return $false
}
function Confirm-DpAnimationView {
    param([int]$Page)
    $prior=$null
    $settle=[Diagnostics.Stopwatch]::StartNew()
    while($settle.ElapsedMilliseconds -lt 1200){
        $icons=@([OriginalDesktopReader]::Read($script:originalDesktop))
        Assert-DpPageView -Page $Page -Icons $icons -VerifyPhysical
    if((Get-Command Sync-DpSecondaryIcons -ErrorAction SilentlyContinue) -and -not(Test-Path -LiteralPath (Join-Path $script:DpStore 'transition.xml'))){Sync-DpSecondaryIcons $icons}
        $signature=($icons | Sort-Object Key | ForEach-Object {"$($_.Key)|$($_.X)|$($_.Y)"}) -join "`n"
        if($null -ne $prior -and $signature -eq $prior){return $icons}
        $prior=$signature
        Start-Sleep -Milliseconds 15
    }
    throw 'Target icon positions did not settle; transition blocked.'
}
function Assert-DpPageView {
    param([int]$Page,[object[]]$Icons,[switch]$VerifyPhysical,[object]$FilePlan)
    $nativeAttributes='DeskPagesFileAttributes' -as [type]
    $visibilityPolicy=$ExecutionContext.SessionState.InvokeCommand.GetCommand('Test-DpItemVisible',[Management.Automation.CommandTypes]::All)
    $keys=@{};foreach($icon in $Icons){$keys[[string]$icon.Key]=$true}
    foreach($system in $script:DpState.SystemIconBackup) {
        $shown=$false
        $aliases=@([string]$system.Id)
        if($system.Id -eq '{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}'){$aliases+=@('{26EE0668-A00A-44D7-9371-BEB064C98683}')}
        foreach($icon in $Icons) {
            foreach($id in $aliases){if(([string]$icon.Key).IndexOf($id,[StringComparison]::OrdinalIgnoreCase) -ge 0){$shown=$true;break}}
            if($shown){break}
        }
        $shared=$script:DpState.PSObject.Properties['Workspace'] -and ($system.Id -in @($script:DpState.Workspace.SystemPinned) -or ((Get-Command Test-DpSecondarySystem -ErrorAction SilentlyContinue) -and (Test-DpSecondarySystem $system.Id)))
        if($shared -and -not $shown){throw 'A pinned system icon is not ready; layout saving is blocked.'}
        if($Page -ne 1 -and -not $shared -and $shown){throw 'System icons from page 1 are still being displayed; layout saving is blocked.'}
        if(($Page -eq 1 -or $shared) -and $system.Exists -and [int]$system.Value -eq 0 -and -not $shown){throw 'An explicitly visible system icon is not ready; layout saving is blocked.'}
    }
    if($null -ne $FilePlan){
        if([int]$FilePlan.Page -ne $Page){throw 'Verification plan belongs to another page.'}
        [DeskPagesFileAttributes]::VerifyMembership([string[]]$FilePlan.Paths,[bool[]]$FilePlan.Expected,[string[]]@($keys.Keys),[bool]$VerifyPhysical)
        return
    }
    foreach($entry in $script:DpState.Items) {
        # One filesystem query per tracked item. Test-Path invokes the PS
        # provider and repeats the same query before GetAttributes, on every
        # settle sample. Missing files are allowed; access/I/O failures are not.
        if($nativeAttributes){$attrs=[DeskPagesFileAttributes]::Read($entry.Path);if($attrs -lt 0){continue}}
        else{
            try {$attrs=[int][IO.File]::GetAttributes($entry.Path)}
            catch [IO.FileNotFoundException] {continue}
            catch [IO.DirectoryNotFoundException] {continue}
        }
        if (($attrs -band 1024) -ne 0) {continue}
        $shown=$keys.ContainsKey([string]$entry.Path)
        $expected=if($visibilityPolicy){& $visibilityPolicy $entry $Page}else{[int]$entry.Page -eq $Page -or ($entry.PSObject.Properties['Pinned'] -and [bool]$entry.Pinned)}
        if($VerifyPhysical){
            # Validate attributes and Explorer membership against the same
            # fresh file query. Do not scan every file/policy a second time.
            $hidden=($attrs -band 2) -ne 0
            $shouldHide=-not $expected
            if($hidden -ne $shouldHide -or ($shouldHide -and ($attrs -band 6) -ne 6)){
                throw 'Physical file visibility does not match the target page; transition blocked.'
            }
        }
        if ($expected -and -not $shown) {throw 'Page view is incomplete; layout saving is blocked.'}
        if (-not $expected -and $shown) {throw 'Page view contains another page; layout saving is blocked.'}
    }
}

function Repair-DpPrimaryPlacement {param([int]$Page,[object[]]$Icons)
    if(-not $script:DpState.PSObject.Properties['Workspace'] -or -not $script:DpState.Workspace.PrimaryOnly){return $Icons}
    $p=@(Get-DpPageScreens)[0];$spacing=[DeskPagesLayout]::Spacing($script:originalDesktop)
    $outside=@($Icons | Where-Object {$_.X -lt $p.Left -or $_.Y -lt $p.Top -or $_.X -ge $p.Right -or $_.Y -ge $p.Bottom})
    if(-not $outside.Count){return $Icons}
    $trusted=@{};$path=Join-Path $script:DpLayoutStore "page-$Page.xml"
    if(Test-Path -LiteralPath $path){foreach($icon in (Import-Clixml -LiteralPath $path).Icons){$trusted[[string]$icon.Key]=$icon}}
    $candidates=@(foreach($icon in $Icons){
        if($icon -in $outside -and $trusted.ContainsKey([string]$icon.Key)){Copy-DpData $trusted[[string]$icon.Key]}else{Copy-DpData $icon}
    })
    $saved=@(Get-DpScopedLayoutIcons -Saved $candidates -Current $Icons)
    $targets=@(Resolve-DpLayoutTargets -Saved $saved -Current $Icons)
    if($targets.Count){$null=[DeskPagesLayout]::Restore($script:originalDesktop,[string[]]@($targets | ForEach-Object {$_.Id}),[int[]]@($targets | ForEach-Object {$_.X}),[int[]]@($targets | ForEach-Object {$_.Y}))}
    $clock=[Diagnostics.Stopwatch]::StartNew()
    do{
        $actual=@(Read-DpVisibleIcons);Assert-DpPageView -Page $Page -Icons $actual
        $outside=@($actual | Where-Object {$_.X -lt $p.Left -or $_.Y -lt $p.Top -or $_.X -ge $p.Right -or $_.Y -ge $p.Bottom})
        $byId=@{};foreach($icon in $actual){$byId[$icon.Id]=$icon}
        $positioned=$true
        foreach($target in $targets){
            $icon=$byId[$target.Id]
            if($null -eq $icon -or [Math]::Abs($icon.X-$target.X) -gt 2 -or [Math]::Abs($icon.Y-$target.Y) -gt 2){$positioned=$false;break}
        }
        if(-not $outside.Count -and $positioned){return $actual}
        Start-Sleep -Milliseconds 25
    }while($clock.ElapsedMilliseconds -lt 1200)
    throw 'Explorer has not retained the primary display layout; layout saving is blocked.'
}
