function Sync-DpSnapshotScene {
    if(-not [DeskPagesHost]::SnapshotCacheEnabled){return}
    [DeskPagesHost]::TrackSnapshotItems([string[]]@(foreach($item in @($script:DpState.Items | Sort-Object Path)){"$($item.Path)|$($item.Page)|$($item.Pinned)|$($item.Secondary)"}))
    $parts=@("PrimaryOnly=$($script:DpState.Workspace.PrimaryOnly)")
    if($script:DpState.PSObject.Properties['Workspace']){$parts+=@($script:DpState.Workspace.SystemPinned | Sort-Object);$parts+=@(foreach($icon in @($script:DpState.Workspace.SecondaryIcons | Sort-Object Key)){"$($icon.Key)|$($icon.X)|$($icon.Y)"})}
    $parts+=@(foreach($icon in @($script:DpState.SystemIconBackup | Sort-Object Id)){"$($icon.Id)|$($icon.Exists)|$($icon.Value)"})
    [DeskPagesHost]::SnapshotSceneContext(($parts -join "`n"))
}
function Initialize-DpSnapshotLayouts {
    # Startup/workspace restoration only; never read layouts on the input path.
    $script:DpLastLayoutSignature=@{}
    $current=@()
    $grid=Get-Command Get-DpGridLayoutIcons -ErrorAction SilentlyContinue
    if($grid){$current=@([OriginalDesktopReader]::Read($script:originalDesktop))}
    foreach($file in @(Get-ChildItem -LiteralPath $script:DpLayoutStore -Filter 'page-*.xml' -ErrorAction SilentlyContinue)){
        try{
            $layout=Import-Clixml -LiteralPath $file.FullName
            if($file.BaseName -ne ('page-'+[int]$layout.Page)){continue}
            $icons=@($layout.Icons);if($grid){$icons=@(Get-DpGridLayoutIcons -Saved $icons -Current $current)}
            $script:DpLastLayoutSignature[[int]$layout.Page]=($icons | Sort-Object -Property @('Key','Name') | ForEach-Object {"$($_.Key)|$($_.Name)|$($_.X)|$($_.Y)"}) -join "`n"
        }catch{Write-DpLog ('Saved screenshot geometry unavailable: '+$file.Name)}
    }
}
function Get-DpSnapshotKey {
    param([int]$Page,[object[]]$Icons)
    if($null -ne $Icons){$signature=($Icons | Sort-Object -Property @('Key','Name') | ForEach-Object {"$($_.Key)|$($_.Name)|$($_.X)|$($_.Y)"}) -join "`n"}
    elseif($script:DpLastLayoutSignature -and $script:DpLastLayoutSignature.ContainsKey($Page)){$signature=$script:DpLastLayoutSignature[$Page]}
    else{return ''}
    $hash=[Security.Cryptography.SHA256]::Create()
    try{
        $stamp='';if($script:hostReady -and [DeskPagesHost]::SnapshotCacheEnabled){$stamp=[DeskPagesHost]::SnapshotPageStamp($Page);if(-not $stamp){return ''}}
        return [string]$Page+':'+([BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($signature)))).Replace('-','')+$(if($stamp){':'+$stamp}else{''})
    }
    finally{$hash.Dispose()}
}
function Start-DpNavigationSample {if($script:hostReady){[DeskPagesHost]::BeginNavigationSample()}}
function Remember-DpSnapshotKey {param([int]$Page,[string]$Key)
    if(-not $script:DpSnapshotKeys){$script:DpSnapshotKeys=@{}}
    if($Key){$script:DpSnapshotKeys[$Page]=$Key}
}
function Try-DpCachedPreview {param([int]$Source,[int]$Target,[int]$Direction)
    if(-not [DeskPagesHost]::SnapshotCacheEnabled){return $false}
    Sync-DpSnapshotScene
    if(-not $script:DpSnapshotKeys){$script:DpSnapshotKeys=@{}}
    foreach($page in @($Source,$Target)){
        $known=[DeskPagesHost]::SavedSnapshotKey($page)
        $expected=Get-DpSnapshotKey -Page $page
        if($known -and $expected -and $known -ceq $expected){$script:DpSnapshotKeys[$page]=$known}else{$script:DpSnapshotKeys.Remove($page)}
    }
    if(-not $script:DpSnapshotKeys.ContainsKey($Source) -or -not $script:DpSnapshotKeys.ContainsKey($Target)){return $false}
    return [DeskPagesHost]::TryBeginCachedPreview($Direction,$script:DpSnapshotKeys[$Source],$script:DpSnapshotKeys[$Target])
}
function Set-DpSnapshotSource {param([int]$Page)
    if([DeskPagesHost]::SnapshotCacheEnabled){Sync-DpSnapshotScene;$key=Get-DpSnapshotKey -Page $Page;Remember-DpSnapshotKey $Page $key;[DeskPagesHost]::SetSnapshotSource($key)}
}
function Set-DpSnapshotTarget {param([int]$Page,[object[]]$Icons)
    if([DeskPagesHost]::SnapshotCacheEnabled){Sync-DpSnapshotScene;$key=Get-DpSnapshotKey -Page $Page -Icons $Icons;Remember-DpSnapshotKey $Page $key;[DeskPagesHost]::SetSnapshotTarget($key)}
}
function Warm-DpCurrentSnapshot {
    if($script:DpSuspended -or -not [DeskPagesHost]::SnapshotCacheEnabled -or (Test-Path -LiteralPath (Join-Path $script:DpStore 'transition.xml'))){return}
    Sync-DpSnapshotScene
    $page=[int]$script:DpState.Current
    Save-DpVerifiedSourceLayout $page
    # ShouldWarm is event driven. A shell icon-image change may keep exactly
    # the same membership, labels and positions, so key equality is not a veto.
    $key=Get-DpSnapshotKey -Page $page;Remember-DpSnapshotKey $page $key
    if(-not [DeskPagesHost]::SnapshotRefreshRequired -and -not [DeskPagesHost]::NeedsSnapshotCapture($key)){return}
    [DeskPagesHost]::WarmSnapshot($key)
}
